import 'package:intl/intl.dart';

import '../app_info.dart';

String dayKey(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

/// Seconds spent in one app on one day on one device.
class UsageEntry {
  const UsageEntry({
    required this.day,
    required this.deviceId,
    required this.deviceType,
    required this.deviceName,
    required this.app,
    required this.seconds,
  });
  final String day;
  final String deviceId;
  final String deviceType; // windows | android | chrome
  final String deviceName;
  final String app;
  final int seconds;
}

class DeviceRef {
  const DeviceRef(this.id, this.type, this.name);
  final String id;
  final String type;
  final String name;
}

/// Usage for the selected range, merged across all devices.
/// `deviceId` (optional) filters everything below to a single device.
class UsageData {
  UsageData({
    required this.days,
    required this.allEntries,
    required this.overrides,
    this.offline = false,
    this.deviceId,
  });

  final int days;
  final List<UsageEntry> allEntries;
  final Map<String, String> overrides; // app -> user category
  final bool offline;
  final String? deviceId;

  UsageData withDevice(String? id) => UsageData(
        days: days,
        allEntries: allEntries,
        overrides: overrides,
        offline: offline,
        deviceId: id,
      );

  late final bool hasWindows = allEntries.any((e) => e.deviceType == 'windows');

  /// Entries behind every total on screen. When a Windows PC is present, the
  /// Chrome extension's websites are NOT added on top (they are a breakdown of
  /// the PC's Chrome time, so adding them would count that time twice).
  late final List<UsageEntry> entries = deviceId != null
      ? allEntries.where((e) => e.deviceId == deviceId).toList()
      : (hasWindows
          ? allEntries.where((e) => e.deviceType != 'chrome').toList()
          : allEntries);

  /// Websites from the Chrome extension (shown as their own list).
  late final List<MapEntry<String, int>> websites = () {
    final m = <String, int>{};
    for (final e in allEntries) {
      if (e.deviceType == 'chrome') m[e.app] = (m[e.app] ?? 0) + e.seconds;
    }
    return m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }();

  /// Every device that has data in this range (ignores the filter).
  late final List<DeviceRef> devices = () {
    final m = <String, DeviceRef>{};
    for (final e in allEntries) {
      m.putIfAbsent(e.deviceId, () => DeviceRef(e.deviceId, e.deviceType, e.deviceName));
    }
    return m.values.toList()..sort((a, b) => a.type.compareTo(b.type));
  }();

  late final Map<String, int> deviceTotals = () {
    final m = <String, int>{};
    for (final e in allEntries) {
      m[e.deviceId] = (m[e.deviceId] ?? 0) + e.seconds;
    }
    return m;
  }();

  late final Map<String, int> totals = () {
    final m = <String, int>{};
    for (final e in entries) {
      m[e.app] = (m[e.app] ?? 0) + e.seconds;
    }
    return m;
  }();

  late final Map<String, int> daily = () {
    final m = <String, int>{};
    for (final e in entries) {
      m[e.day] = (m[e.day] ?? 0) + e.seconds;
    }
    return m;
  }();

  late final Map<String, Set<String>> typesByApp = () {
    final m = <String, Set<String>>{};
    for (final e in entries) {
      (m[e.app] ??= <String>{}).add(e.deviceType);
    }
    return m;
  }();

  late final List<MapEntry<String, int>> apps =
      (totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value)));

  late final int total = apps.fold<int>(0, (s, e) => s + e.value);

  String catOf(String app) {
    final o = overrides[app];
    if (o != null) return o;
    final d = defaultCategory(app);
    if (d != 'Other') return d;
    if (typesByApp[app]?.contains('chrome') ?? false) return 'Browsing';
    return 'Other';
  }

  late final List<MapEntry<String, int>> cats = () {
    final m = <String, int>{};
    for (final e in apps) {
      final c = catOf(e.key);
      m[c] = (m[c] ?? 0) + e.value;
    }
    return m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }();
}
