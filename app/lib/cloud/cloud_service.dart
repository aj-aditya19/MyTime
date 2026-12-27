import 'package:flutter/foundation.dart';

import '../config.dart';
import '../models/usage_data.dart';
import '../services/database.dart';
import '../services/device.dart';
import 'firebase_rest.dart';

/// Login state + all Firestore reads/writes.
///
/// Data layout (same in the Chrome extension):
///   users/{uid}/days/{day}_{deviceId}  ->  day, deviceId, deviceName, deviceType,
///                                          updatedAt, apps { appName: seconds }
///   users/{uid}/meta/categories        ->  map { appName: category }
class CloudService extends ChangeNotifier {
  CloudService(this.db, this.api);
  final UsageDb db;
  final FirebaseRest api;

  AuthSession? _session;
  bool skipped = false;

  bool get configured => firebaseConfigured;
  bool get signedIn => _session != null;
  String? get email => _session?.email;
  String? get uid => _session?.uid;

  Future<void> init() async {
    skipped = (await db.getSetting('skip_login')) == '1';
    final rt = await db.getSetting('refresh_token');
    final em = await db.getSetting('email');
    final savedUid = await db.getSetting('uid');
    if (configured && rt != null && em != null) {
      final old = AuthSession(
        uid: savedUid ?? '',
        email: em,
        idToken: '',
        refreshToken: rt,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(0),
      );
      try {
        await _setSession(await api.refresh(old));
      } on CloudException catch (e) {
        if (e.code == 'NETWORK' && savedUid != null) {
          _session = old; // offline: stay signed in, refresh later
        } else {
          await _clear();
        }
      }
    }
    notifyListeners();
  }

  Future<void> _setSession(AuthSession s) async {
    _session = s;
    await db.setSetting('refresh_token', s.refreshToken);
    await db.setSetting('email', s.email);
    await db.setSetting('uid', s.uid);
  }

  Future<void> _clear() async {
    _session = null;
    for (final k in ['refresh_token', 'email', 'uid']) {
      await db.deleteSetting(k);
    }
  }

  Future<void> signIn(String email, String password) async {
    await _setSession(await api.signIn(email.trim(), password));
    await db.setSetting('skip_login', '0');
    skipped = false;
    notifyListeners();
  }

  Future<void> signUp(String email, String password) async {
    await _setSession(await api.signUp(email.trim(), password));
    await db.setSetting('skip_login', '0');
    skipped = false;
    notifyListeners();
  }

  Future<void> resetPassword(String email) =>
      api.sendPasswordReset(email.trim());

  Future<void> signOut() async {
    await _clear();
    notifyListeners();
  }

  Future<void> continueOffline() async {
    skipped = true;
    await db.setSetting('skip_login', '1');
    notifyListeners();
  }

  Future<void> requireLogin() async {
    skipped = false;
    await db.setSetting('skip_login', '0');
    notifyListeners();
  }

  /// A valid ID token (refreshes when needed). Throws CloudException(NETWORK) offline.
  Future<String?> _token() async {
    final s = _session;
    if (s == null) return null;
    if (s.idToken.isEmpty || s.needsRefresh) {
      try {
        _session = await api.refresh(s);
        await db.setSetting('refresh_token', _session!.refreshToken);
        await db.setSetting('uid', _session!.uid);
      } on CloudException catch (e) {
        if (e.code != 'NETWORK') {
          await _clear();
          notifyListeners();
        }
        rethrow;
      }
    }
    return _session?.idToken;
  }

  // ---- data --------------------------------------------------------------

  Future<void> pushDay(DeviceInfo d, String day, Map<String, int> apps) async {
    final t = await _token();
    final s = _session;
    if (t == null || s == null) return;
    await api.setDocument(
      'users/${s.uid}/days/${day}_${d.id}',
      {
        'day': day,
        'deviceId': d.id,
        'deviceName': d.name,
        'deviceType': d.type,
        'updatedAt': DateTime.now(),
        'apps': apps,
      },
      t,
    );
  }

  Future<List<UsageEntry>> fetchEntries(String from, String to) async {
    final t = await _token();
    final s = _session;
    if (t == null || s == null) return [];
    final docs = await api.queryDays(s.uid, from, to, t);

    // If two documents claim the same device+day (e.g. an id edited by hand),
    // use only the newest one so the time is never counted twice.
    final latest = <String, Map<String, dynamic>>{};
    for (final doc in docs) {
      final key = '${doc['day']}|${doc['deviceId']}';
      final cur = latest[key];
      if (cur == null ||
          '${doc['updatedAt']}'.compareTo('${cur['updatedAt']}') > 0) {
        latest[key] = doc;
      }
    }

    final out = <UsageEntry>[];
    for (final doc in latest.values) {
      final apps = (doc['apps'] as Map?) ?? const {};
      for (final e in apps.entries) {
        out.add(UsageEntry(
          day: '${doc['day']}',
          deviceId: '${doc['deviceId']}',
          deviceType: '${doc['deviceType']}',
          deviceName: '${doc['deviceName']}',
          app: '${e.key}',
          seconds: (e.value as num).toInt(),
        ));
      }
    }
    return out;
  }

  /// Removes a device and all of its history from the cloud.
  Future<void> deleteDevice(String deviceId) async {
    final t = await _token();
    final s = _session;
    if (t == null || s == null) return;
    for (final d in await api.queryByDevice(s.uid, deviceId, t)) {
      await api.deleteByName(d['name'] as String, t);
    }
  }

  /// Merges the history of [oldId] into this device and deletes [oldId].
  /// Where both have the same day, the bigger number per app wins (they are
  /// duplicates of the same usage, so numbers must not be added together).
  Future<void> moveDevice(String oldId, DeviceInfo to) async {
    if (oldId == to.id) return; // never delete our own documents
    final t = await _token();
    final s = _session;
    if (t == null || s == null) return;
    for (final d in await api.queryByDevice(s.uid, oldId, t)) {
      final f = (d['fields'] as Map).cast<String, dynamic>();
      final day = '${f['day']}';
      final path = 'users/${s.uid}/days/${day}_${to.id}';

      final existing = await api.getDocument(path, t);
      final ea = (existing?['apps'] as Map?)?.cast<String, dynamic>() ??
          const <String, dynamic>{};
      final oa = (f['apps'] as Map?)?.cast<String, dynamic>() ??
          const <String, dynamic>{};
      final apps = <String, dynamic>{};
      for (final k in {...ea.keys, ...oa.keys}) {
        final a = (ea[k] as num?)?.toInt() ?? 0;
        final b = (oa[k] as num?)?.toInt() ?? 0;
        apps[k] = a > b ? a : b;
      }

      await api.setDocument(
        path,
        {
          'day': day,
          'deviceId': to.id,
          'deviceName': to.name,
          'deviceType': to.type,
          'updatedAt': DateTime.now(),
          'apps': apps,
        },
        t,
      );
      await api.deleteByName(d['name'] as String, t);
    }
  }

  Future<Map<String, String>> fetchCategories() async {
    final t = await _token();
    final s = _session;
    if (t == null || s == null) return {};
    final doc = await api.getDocument('users/${s.uid}/meta/categories', t);
    final m = (doc?['map'] as Map?) ?? const {};
    return {for (final e in m.entries) '${e.key}': '${e.value}'};
  }

  Future<void> saveCategories(Map<String, String> all) async {
    final t = await _token();
    final s = _session;
    if (t == null || s == null) return;
    await api.setDocument('users/${s.uid}/meta/categories', {'map': all}, t);
  }
}
