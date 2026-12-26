import 'dart:async';
import 'dart:io' show pid;

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../app_info.dart';
import 'database.dart';
import 'win_foreground.dart';

/// Polls the foreground window and records usage.
class Tracker {
  Tracker(this.db);
  final UsageDb db;

  /// App currently being counted (null when idle / paused).
  final ValueNotifier<String?> currentApp = ValueNotifier(null);
  final ValueNotifier<bool> paused = ValueNotifier(false);

  /// Bumped every time new data is written, so the UI can refresh.
  final ValueNotifier<int> dataVersion = ValueNotifier(0);

  int idleLimitSeconds = 120;

  /// Fullscreen GAMES (category "Gaming") keep counting without keyboard/mouse
  /// input (gamepad, cutscenes). Every other app stops counting when you are
  /// idle, even if it is maximized / fullscreen.
  bool keepGamesActive = true;

  // Never counted (lock screen etc.)
  static const _skip = {'logonui.exe', 'lockapp.exe'};
  // Game launchers are Gaming apps but must not count while idle.
  static const _launchers = {
    'steam.exe',
    'epicgameslauncher.exe',
    'launcherpatcher.exe',
    'rockstargameslauncher.exe',
    'launcher.exe',
    'battle.net.exe',
    'eadesktop.exe',
    'origin.exe',
    'upc.exe',
    'ubisoftconnect.exe',
    'galaxyclient.exe',
  };

  final Map<String, int> _pendingMs = {}; // "day|app" -> milliseconds
  final DateFormat _dayFmt = DateFormat('yyyy-MM-dd');
  Map<String, String> _overrides = {};
  DateTime _last = DateTime.now();
  Timer? _tick;
  Timer? _flushTimer;
  Timer? _catTimer;

  Future<void> start() async {
    paused.value = (await db.getSetting('paused')) == '1';
    idleLimitSeconds =
        int.tryParse(await db.getSetting('idle_limit') ?? '') ?? 120;
    keepGamesActive = (await db.getSetting('fullscreen_active')) != '0';
    _overrides = await db.categoryOverrides();
    _last = DateTime.now();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    _flushTimer = Timer.periodic(const Duration(seconds: 5), (_) => flush());
    _catTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      _overrides = await db.categoryOverrides();
    });
  }

  bool _isGame(String app) =>
      (_overrides[app] ?? defaultCategory(app)) == 'Gaming';

  void _onTick() {
    // Count REAL elapsed time, not "1 per tick" (a busy game makes our timer late).
    final now = DateTime.now();
    var deltaMs = now.difference(_last).inMilliseconds;
    _last = now;
    if (deltaMs <= 0) return;
    if (deltaMs > 5000)
      deltaMs = 1000; // sleep / hibernate: don't credit the gap

    if (paused.value) {
      currentApp.value = null;
      return;
    }

    final fg = WinForeground.active();
    if (fg == null) {
      currentApp.value = null;
      return;
    }

    final lower = fg.name.toLowerCase();
    if (_skip.contains(lower)) {
      currentApp.value = null;
      return;
    }

    final idle = WinForeground.idleSeconds() >= idleLimitSeconds;
    final bypass = keepGamesActive &&
        fg.fullscreen &&
        !_launchers.contains(lower) &&
        _isGame(fg.name);
    if (idle && !bypass) {
      currentApp.value = null; // idle, screen off or screen saver: don't count
      return;
    }

    currentApp.value = fg.name;
    final key = '${_dayFmt.format(now)}|${fg.name}';
    _pendingMs[key] = (_pendingMs[key] ?? 0) + deltaMs;
  }

  Future<void>? _flushing;

  /// Timer, sync and quit all call this; never run two writes at once
  /// (that counted the same seconds twice).
  Future<void> flush() {
    return _flushing ??= _write().whenComplete(() {
      _flushing = null;
    });
  }

  Future<void> _write() async {
    var wrote = false;
    try {
      if (!await db.claimTracker(pid)) {
        _pendingMs.clear(); // another copy of the app is already counting
        return;
      }
      for (final key in _pendingMs.keys.toList()) {
        final secs = (_pendingMs[key] ?? 0) ~/ 1000;
        if (secs == 0) continue;
        final i = key.indexOf('|');
        // subtract BEFORE awaiting so ticks during the write aren't lost
        _pendingMs[key] = _pendingMs[key]! - secs * 1000;
        try {
          await db.addSeconds(key.substring(0, i), key.substring(i + 1), secs);
        } catch (_) {
          _pendingMs[key] = (_pendingMs[key] ?? 0) + secs * 1000;
          rethrow;
        }
        wrote = true;
      }
      _pendingMs.removeWhere((_, v) => v <= 0);
    } catch (e) {
      debugPrint('TRACKER SAVE ERROR: $e'); // retried on the next flush
    }
    if (wrote) dataVersion.value++;
  }

  Future<void> setPaused(bool value) async {
    paused.value = value;
    await db.setSetting('paused', value ? '1' : '0');
  }

  Future<void> setIdleLimit(int seconds) async {
    idleLimitSeconds = seconds;
    await db.setSetting('idle_limit', '$seconds');
  }

  Future<void> setKeepGamesActive(bool value) async {
    keepGamesActive = value;
    await db.setSetting('fullscreen_active', value ? '1' : '0');
  }

  Future<void> dispose() async {
    _tick?.cancel();
    _flushTimer?.cancel();
    _catTimer?.cancel();
    await flush();
    await db.releaseTracker(pid);
  }
}
