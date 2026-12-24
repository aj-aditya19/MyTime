import 'dart:io';

import 'package:flutter/services.dart';

enum UsageAccess {
  granted,

  /// Setup is fine, the user just has not switched "Usage access" on.
  denied,

  /// MainActivity.kt from android_native was not installed (channel missing).
  notSetUp,
}

/// Android screen-time via UsageStatsManager (see android_native/MainActivity.kt).
class AndroidUsage {
  static const _ch = MethodChannel('time_tracker/usage');

  static Future<UsageAccess> access() async {
    if (!Platform.isAndroid) return UsageAccess.denied;
    try {
      final ok = await _ch.invokeMethod<bool>('hasPermission');
      return ok == true ? UsageAccess.granted : UsageAccess.denied;
    } on MissingPluginException {
      return UsageAccess.notSetUp;
    } catch (_) {
      return UsageAccess.denied;
    }
  }

  static Future<bool> hasPermission() async =>
      (await access()) == UsageAccess.granted;

  static Future<void> openSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod('openSettings');
    } catch (_) {}
  }

  /// ANDROID_ID: stable per phone (and per app signing key). Null if unavailable.
  static Future<String?> hardwareId() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _ch.invokeMethod<String>('getDeviceId');
    } catch (_) {
      return null;
    }
  }

  /// app label -> seconds in the foreground between [start] and [end].
  static Future<Map<String, int>> usage(DateTime start, DateTime end) async {
    final res = await _ch.invokeListMethod<Map>('getUsage', {
          'start': start.millisecondsSinceEpoch,
          'end': end.millisecondsSinceEpoch,
        }) ??
        [];
    final out = <String, int>{};
    for (final m in res) {
      final label = (m['label'] ?? m['package']).toString();
      final secs = ((m['ms'] as num) / 1000).round();
      if (secs > 0 && label.isNotEmpty) out[label] = (out[label] ?? 0) + secs;
    }
    return out;
  }
}
