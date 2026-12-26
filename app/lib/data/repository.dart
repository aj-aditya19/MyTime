import 'dart:io';

import '../cloud/cloud_service.dart';
import '../models/usage_data.dart';
import '../services/android_usage.dart';
import '../services/database.dart';
import '../services/device.dart';

class _Remote {
  _Remote(this.key, this.at, this.entries, this.cats);
  final String key;
  final DateTime at;
  final List<UsageEntry> entries;
  final Map<String, String> cats;
}

/// Builds the merged view: this device live + every other device from Firestore.
class UsageRepository {
  UsageRepository(
      {required this.db, required this.cloud, required this.device});
  final UsageDb db;
  final CloudService cloud;
  final DeviceInfo device;

  _Remote? _cache;

  void clearCache() => _cache = null;

  Future<UsageData> load(int days, {bool refreshRemote = false}) async {
    final now = DateTime.now();
    final from = dayKey(now.subtract(Duration(days: days - 1)));
    final to = dayKey(now);
    final overrides = Map<String, String>.of(await db.categoryOverrides());
    var offline = false;
    var remote = <UsageEntry>[];

    if (cloud.signedIn) {
      final key = '$from|$to';
      final c = _cache;
      final fresh = c != null &&
          c.key == key &&
          DateTime.now().difference(c.at) <
              Duration(seconds: days == 1 ? 60 : 300);
      if (!refreshRemote && fresh) {
        remote = c.entries;
        overrides.addAll(c.cats);
      } else {
        try {
          remote = await cloud.fetchEntries(from, to);
          final cats = await cloud.fetchCategories();
          overrides.addAll(cats);
          _cache = _Remote(key, DateTime.now(), remote, cats);
        } catch (_) {
          offline = true;
          if (c != null && c.key == key) {
            remote = c.entries;
            overrides.addAll(c.cats);
          }
        }
      }
    }

    final entries = <UsageEntry>[];
    if (Platform.isWindows) {
      // local database is complete for this PC
      for (final r in await db.rowsBetween(from, to)) {
        entries.add(UsageEntry(
          day: r['day'] as String,
          deviceId: device.id,
          deviceType: device.type,
          deviceName: device.name,
          app: r['app'] as String,
          seconds: (r['seconds'] as int?) ?? 0,
        ));
      }
      entries.addAll(remote.where((e) => e.deviceId != device.id));
    } else {
      // phone: live numbers for today (or the last week when the cloud isn't
      // available), older days come from the cloud copy of this phone.
      final localDays =
          (cloud.signedIn && !offline) ? 1 : (days > 7 ? 7 : days);
      final localSet = <String>{};
      if (await AndroidUsage.hasPermission()) {
        for (var i = 0; i < localDays; i++) {
          final dt = now.subtract(Duration(days: i));
          final start = DateTime(dt.year, dt.month, dt.day);
          final end = i == 0 ? now : start.add(const Duration(days: 1));
          final apps = await AndroidUsage.usage(start, end);
          final day = dayKey(dt);
          localSet.add(day);
          apps.forEach((app, secs) => entries.add(UsageEntry(
                day: day,
                deviceId: device.id,
                deviceType: device.type,
                deviceName: device.name,
                app: app,
                seconds: secs,
              )));
        }
      }
      entries.addAll(remote.where(
          (e) => !(e.deviceId == device.id && localSet.contains(e.day))));
    }

    return UsageData(
        days: days,
        allEntries: _mergeSameDevice(entries),
        overrides: overrides,
        offline: offline);
  }

  /// Same type + same name = one device, even if it got several ids (new
  /// login, reinstall, cleared data). Copies of the same day and app are the
  /// same usage, so the biggest value is kept instead of adding them.
  /// Only the view is merged; nothing is deleted from the cloud.
  List<UsageEntry> _mergeSameDevice(List<UsageEntry> all) {
    String keyOf(String type, String name) =>
        '$type|${name.trim().toLowerCase()}';

    // this device's own id and name win, so it shows as "(this device)"
    final mine = keyOf(device.type, device.name);
    final ids = <String, String>{mine: device.id};
    final names = <String, String>{mine: device.name};

    final merged = <String, UsageEntry>{};
    for (final e in all) {
      // an old name of this same id still belongs to this device
      final key =
          e.deviceId == device.id ? mine : keyOf(e.deviceType, e.deviceName);
      final id = ids.putIfAbsent(key, () => e.deviceId);
      final name = names.putIfAbsent(key, () => e.deviceName);
      final slot = '$id|${e.day}|${e.app}';
      final current = merged[slot];
      if (current == null || e.seconds > current.seconds) {
        merged[slot] = UsageEntry(
          day: e.day,
          deviceId: id,
          deviceType: e.deviceType,
          deviceName: name,
          app: e.app,
          seconds: e.seconds,
        );
      }
    }
    return merged.values.toList();
  }

  Future<void> setCategory(UsageData data, String app, String category) async {
    await db.setCategory(app, category);
    if (cloud.signedIn) {
      try {
        await cloud.saveCategories({...data.overrides, app: category});
        _cache = null;
      } catch (_) {}
    }
  }
}
