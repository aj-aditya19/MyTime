import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../cloud/cloud_service.dart';
import '../cloud/firebase_rest.dart';
import '../models/usage_data.dart';
import 'android_usage.dart';
import 'database.dart';
import 'device.dart';
import 'tracker.dart';

/// Pushes this device's usage to Firestore (idempotent: it rewrites this
/// device's own day documents with absolute totals).
class SyncService {
  SyncService({
    required this.db,
    required this.cloud,
    required this.device,
    this.tracker,
  });

  final UsageDb db;
  final CloudService cloud;
  final DeviceInfo device;
  final Tracker? tracker;

  final ValueNotifier<String> status = ValueNotifier('Not signed in');
  Timer? _timer;
  bool _busy = false;
  bool _wasSignedIn = false;
  DateTime? _pausedUntil; // set when the Firebase quota is used up
  DateTime? _retryFullAt; // don't repeat a failed full upload every minute
  String? _dayError; // first day that failed in the current run

  void start() {
    _wasSignedIn = cloud.signedIn;
    cloud.addListener(_onCloud);
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => syncNow());
    syncNow();
  }

  void _onCloud() {
    final now = cloud.signedIn;
    if (now && !_wasSignedIn) syncNow(full: true);
    if (!now)
      status.value = cloud.configured ? 'Not signed in' : 'Offline mode';
    _wasSignedIn = now;
  }

  Future<void> syncNow({bool full = false}) async {
    if (!cloud.configured) {
      status.value = 'Configuration error';
      debugPrint('Firebase configuration is invalid.');
      return;
    }
    if (!cloud.signedIn) {
      status.value = 'Not signed in';
      return;
    }
    final wait = _pausedUntil;
    if (!full && wait != null && DateTime.now().isBefore(wait)) return;
    if (_busy) return;
    _busy = true;
    _dayError = null;
    status.value = 'Syncing...';
    try {
      final flag = 'backfilled_${cloud.uid}';
      // one-time: old random device id -> hardware based id (no duplicates)
      var migrated = false;
      final oldId = await db.getSetting('migrate_from');
      if (oldId != null) {
        try {
          if (oldId != device.id) await cloud.moveDevice(oldId, device);
          await db.deleteSetting('migrate_from');
          migrated = true;
        } catch (e) {
          // try again next time, but don't block today's upload
          debugPrint('MIGRATION ERROR: $e');
        }
      }
      final retry = _retryFullAt;
      final needFull = (await db.getSetting(flag)) == null &&
          (retry == null || DateTime.now().isAfter(retry));
      final doFull = full || migrated || needFull;
      var ok = true;
      if (Platform.isWindows) {
        await _pushWindows(doFull);
      } else {
        ok = await _pushAndroid();
      }
      if (!ok) {
        status.value = 'Usage access needed';
      } else if (_dayError != null) {
        if (doFull) {
          _retryFullAt = DateTime.now().add(const Duration(minutes: 30));
        }
        status.value = 'Sync failed for $_dayError';
      } else {
        if (doFull) await db.setSetting(flag, '1');
        _pausedUntil = null;
        status.value = 'Synced ${DateFormat('HH:mm').format(DateTime.now())}';
      }
    } on CloudException catch (e) {
      debugPrint('SYNC ERROR: ${e.code} ${e.message}');
      if (_isQuota(e)) {
        _pausedUntil = DateTime.now().add(const Duration(minutes: 30));
        status.value = 'Firebase daily limit reached, will retry later';
      } else {
        status.value = e.code == 'NETWORK'
            ? 'Offline: ${e.message}'
            : 'Sync failed: ${e.message}';
      }
    } catch (e, stackTrace) {
      debugPrint('SYNC ERROR: $e');
      debugPrint('SYNC STACKTRACE: $stackTrace');

      status.value = 'Sync failed: $e';
    } finally {
      _busy = false;
    }
  }

  bool _isQuota(CloudException e) => e.message.toLowerCase().contains('quota');

  /// Uploads one day. A bad day is noted and skipped so the other days still
  /// sync; problems that affect every day (network, login, rules) are thrown.
  Future<bool> _pushDay(String day, Map<String, int> apps) async {
    try {
      await cloud.pushDay(device, day, apps);
      return true;
    } on CloudException catch (e) {
      const global = {
        'NETWORK',
        'PERMISSION_DENIED',
        'UNAUTHENTICATED',
        'TOKEN_EXPIRED',
        'INVALID_REFRESH_TOKEN',
        'USER_NOT_FOUND',
        'USER_DISABLED',
      };
      if (global.contains(e.code) || _isQuota(e)) rethrow;
      debugPrint('SYNC ERROR for $day: ${e.code} ${e.message}');
      _dayError ??= '$day: ${e.message}';
      return false;
    }
  }

  Future<void> _pushWindows(bool full) async {
    await tracker?.flush();
    final now = DateTime.now();
    final days = full
        ? await db.allDays()
        : [dayKey(now.subtract(const Duration(days: 1))), dayKey(now)];
    for (final d in days) {
      final apps = await db.appsForDay(d);
      if (apps.isEmpty) continue;
      await _pushDay(d, apps);
    }
  }

  Future<bool> _pushAndroid() async {
    if (!await AndroidUsage.hasPermission()) return false;
    final now = DateTime.now();
    final done = ((await db.getSetting('android_final')) ?? '')
        .split(',')
        .where((e) => e.isNotEmpty)
        .toSet();
    // Android only keeps about a week of detailed data on the phone.
    for (var i = 0; i < 7; i++) {
      final dt = now.subtract(Duration(days: i));
      final day = dayKey(dt);
      final isToday = i == 0;
      if (!isToday && done.contains(day)) continue; // already uploaded in full
      final start = DateTime(dt.year, dt.month, dt.day);
      final end = isToday ? now : start.add(const Duration(days: 1));
      final apps = await AndroidUsage.usage(start, end);
      if (apps.isEmpty) continue;
      final sent = await _pushDay(day, apps);
      if (sent && !isToday) done.add(day);
    }
    final keep = done.toList()..sort();
    await db.setSetting('android_final',
        keep.skip(keep.length > 30 ? keep.length - 30 : 0).join(','));
    return true;
  }
}
