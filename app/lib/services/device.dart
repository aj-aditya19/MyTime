import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'android_usage.dart';
import 'database.dart';

/// Identity of this installation.
///
/// The id is derived from a hardware/OS identifier, so signing in again,
/// reinstalling or clearing app data on the SAME computer/phone gives the SAME
/// device id (no duplicate devices):
///   Windows  -> MachineGuid (HKLM\SOFTWARE\Microsoft\Cryptography)
///   Android  -> ANDROID_ID
/// (A MAC address is not used on purpose: Android hides it, adapters change,
///  and VPN/virtual adapters add extra ones.)
class DeviceInfo {
  DeviceInfo(this.id, this.type, this.name);
  final String id;
  final String type; // windows | android
  String name;

  static Future<String?> _hardwareId(UsageDb db) async {
    try {
      if (Platform.isWindows) {
        final cached = await db.getSetting('hw_id');
        if (cached != null && cached.isNotEmpty) return cached;
        final r = await Process.run('reg', [
          'query',
          r'HKLM\SOFTWARE\Microsoft\Cryptography',
          '/v',
          'MachineGuid',
        ]);
        final m = RegExp(r'MachineGuid\s+REG_SZ\s+([0-9a-fA-F-]{8,})')
            .firstMatch('${r.stdout}');
        final guid = m?.group(1)?.toLowerCase();
        if (guid != null) await db.setSetting('hw_id', guid);
        return guid;
      }
      if (Platform.isAndroid) return await AndroidUsage.hardwareId();
    } catch (_) {}
    return null;
  }

  static String _random() {
    final r = Random.secure();
    return List.generate(12, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  static Future<DeviceInfo> load(UsageDb db) async {
    final saved = await db.getSetting('device_id');
    final hw = await _hardwareId(db);

    final String id;
    if (hw != null && hw.isNotEmpty) {
      id = sha256
          .convert(utf8.encode('time-tracker:$hw'))
          .toString()
          .substring(0, 16);
    } else {
      id = saved ?? _random();
    }

    if (saved != id) {
      // Old random id -> new hardware id: the sync service moves the cloud
      // history from the old id to the new one (see SyncService).
      if (saved != null && (await db.getSetting('migrate_from')) == null) {
        await db.setSetting('migrate_from', saved);
      }
      await db.setSetting('device_id', id);
    }

    final type = Platform.isWindows ? 'windows' : 'android';
    final name = await db.getSetting('device_name') ??
        (Platform.isWindows ? Platform.localHostname : 'My phone');
    return DeviceInfo(id, type, name);
  }

  Future<void> rename(UsageDb db, String newName) async {
    name = newName.trim().isEmpty ? name : newName.trim();
    await db.setSetting('device_name', name);
  }
}
