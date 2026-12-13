import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import 'database.dart';
import 'win_foreground.dart';

/// Polls the foreground window once a second and records usage.
class Tracker {
  Tracker(this.db);
  final UsageDb db;

  /// Executable currently being counted (null when idle / paused).
  final ValueNotifier<String?> currentApp = ValueNotifier(null);
  final ValueNotifier<bool> paused = ValueNotifier(false);

  /// Bumped every time new data is written, so the UI can refresh.
  final ValueNotifier<int> dataVersion = ValueNotifier(0);

  int idleLimitSeconds = 120;

  final Map<String, int> _pending = {}; // "day|exe" -> seconds
  final DateFormat _dayFmt = DateFormat('yyyy-MM-dd');
  Timer? _tick;
  Timer? _flushTimer;

  Future<void> start() async {
    paused.value = (await db.getSetting('paused')) == '1';
    idleLimitSeconds =
        int.tryParse(await db.getSetting('idle_limit') ?? '') ?? 120;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    _flushTimer =
        Timer.periodic(const Duration(seconds: 5), (_) => flush());
  }

  void _onTick() {
    if (paused.value) {
      currentApp.value = null;
      return;
    }
    if (WinForeground.idleSeconds() >= idleLimitSeconds) {
      currentApp.value = null;
      return;
    }
    final exe = WinForeground.activeExeName();
    currentApp.value = exe;
    if (exe == null) return;
    final key = '${_dayFmt.format(DateTime.now())}|$exe';
    _pending[key] = (_pending[key] ?? 0) + 1;
  }

  Future<void> flush() async {
    if (_pending.isEmpty) return;
    final snapshot = Map<String, int>.of(_pending);
    _pending.clear();
    for (final e in snapshot.entries) {
      final i = e.key.indexOf('|');
      await db.addSeconds(e.key.substring(0, i), e.key.substring(i + 1), e.value);
    }
    dataVersion.value++;
  }

  Future<void> setPaused(bool value) async {
    paused.value = value;
    await db.setSetting('paused', value ? '1' : '0');
  }

  Future<void> setIdleLimit(int seconds) async {
    idleLimitSeconds = seconds;
    await db.setSetting('idle_limit', '$seconds');
  }

  Future<void> dispose() async {
    _tick?.cancel();
    _flushTimer?.cancel();
    await flush();
  }
}
