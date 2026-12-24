import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class CloudException implements Exception {
  CloudException(this.message, {this.code});
  final String message;
  final String? code;
  @override
  String toString() => message;
}

const _friendly = <String, String>{
  'EMAIL_EXISTS': 'An account with this email already exists. Sign in instead.',
  'EMAIL_NOT_FOUND': 'No account found with this email.',
  'INVALID_PASSWORD': 'Wrong password.',
  'INVALID_LOGIN_CREDENTIALS': 'Wrong email or password.',
  'INVALID_EMAIL': 'That email address looks invalid.',
  'MISSING_EMAIL': 'Enter your email.',
  'MISSING_PASSWORD': 'Enter your password.',
  'WEAK_PASSWORD': 'Password must be at least 6 characters.',
  'USER_DISABLED': 'This account has been disabled.',
  'TOO_MANY_ATTEMPTS_TRY_LATER':
      'Too many attempts. Try again in a few minutes.',
  'OPERATION_NOT_ALLOWED':
      'Email/password sign-in is not enabled in Firebase Authentication.',
  'PERMISSION_DENIED':
      'Firestore rules are blocking access. Publish the rules from the README.',
  'TOKEN_EXPIRED': 'Session expired. Please sign in again.',
  'INVALID_REFRESH_TOKEN': 'Session expired. Please sign in again.',
  'USER_NOT_FOUND': 'Session expired. Please sign in again.',
};

class AuthSession {
  AuthSession({
    required this.uid,
    required this.email,
    required this.idToken,
    required this.refreshToken,
    required this.expiresAt,
  });
  final String uid;
  final String email;
  final String idToken;
  final String refreshToken;
  final DateTime expiresAt;

  bool get needsRefresh =>
      DateTime.now().isAfter(expiresAt.subtract(const Duration(minutes: 2)));
}

class FirebaseRest {
  FirebaseRest(this.apiKey, this.projectId);
  final String apiKey;
  final String projectId;
  final http.Client _c = http.Client();

  static const _auth = 'https://identitytoolkit.googleapis.com/v1/accounts';
  String get _fs =>
      'https://firestore.googleapis.com/v1/projects/$projectId/databases/(default)/documents';

  // ---- auth --------------------------------------------------------------

  Future<AuthSession> signIn(String email, String password) =>
      _authFlow('signInWithPassword', email, password);

  Future<AuthSession> signUp(String email, String password) =>
      _authFlow('signUp', email, password);

  Future<AuthSession> _authFlow(
      String method, String email, String password) async {
    final r = await _send(() => _c.post(
          Uri.parse('$_auth:$method?key=$apiKey'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email,
            'password': password,
            'returnSecureToken': true
          }),
        ));
    final j = _decode(r);
    return AuthSession(
      uid: j['localId'] as String,
      email: (j['email'] ?? email) as String,
      idToken: j['idToken'] as String,
      refreshToken: j['refreshToken'] as String,
      expiresAt:
          DateTime.now().add(Duration(seconds: int.parse('${j['expiresIn']}'))),
    );
  }

  Future<void> sendPasswordReset(String email) async {
    final r = await _send(() => _c.post(
          Uri.parse('$_auth:sendOobCode?key=$apiKey'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'requestType': 'PASSWORD_RESET', 'email': email}),
        ));
    _decode(r);
  }

  Future<AuthSession> refresh(AuthSession old) async {
    final r = await _send(() => _c.post(
          Uri.parse('https://securetoken.googleapis.com/v1/token?key=$apiKey'),
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {
            'grant_type': 'refresh_token',
            'refresh_token': old.refreshToken,
          },
        ));
    final j = _decode(r);
    return AuthSession(
      uid: j['user_id'] as String,
      email: old.email,
      idToken: j['id_token'] as String,
      refreshToken: j['refresh_token'] as String,
      expiresAt: DateTime.now()
          .add(Duration(seconds: int.parse('${j['expires_in']}'))),
    );
  }

  // ---- firestore ---------------------------------------------------------

  Map<String, String> _h(String token) => {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      };

  /// Create or fully replace a document.
  Future<void> setDocument(
      String path, Map<String, dynamic> fields, String token) async {
    final r = await _send(() => _c.patch(
          Uri.parse('$_fs/$path'),
          headers: _h(token),
          body: jsonEncode({'fields': encodeFields(fields)}),
        ));
    _decode(r);
  }

  Future<Map<String, dynamic>?> getDocument(String path, String token) async {
    final r =
        await _send(() => _c.get(Uri.parse('$_fs/$path'), headers: _h(token)));
    if (r.statusCode == 404) return null;
    final j = _decode(r);
    return decodeFields(
        (j['fields'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{});
  }

  /// All `users/{uid}/days` documents with from <= day <= to.
  Future<List<Map<String, dynamic>>> queryDays(
      String uid, String from, String to, String token) async {
    Map<String, dynamic> filter(String op, String v) => {
          'fieldFilter': {
            'field': {'fieldPath': 'day'},
            'op': op,
            'value': {'stringValue': v},
          }
        };
    final body = {
      'structuredQuery': {
        'from': [
          {'collectionId': 'days'}
        ],
        'where': {
          'compositeFilter': {
            'op': 'AND',
            'filters': [
              filter('GREATER_THAN_OR_EQUAL', from),
              filter('LESS_THAN_OR_EQUAL', to),
            ],
          }
        },
      }
    };
    final r = await _send(() => _c.post(
          Uri.parse('$_fs/users/$uid:runQuery'),
          headers: _h(token),
          body: jsonEncode(body),
        ));
    if (r.statusCode < 200 || r.statusCode >= 300) _decode(r); // throws
    final list = jsonDecode(utf8.decode(r.bodyBytes)) as List;
    return [
      for (final item in list)
        if (item is Map && item['document'] != null)
          decodeFields(((item['document'] as Map)['fields'] as Map?)
                  ?.cast<String, dynamic>() ??
              <String, dynamic>{}),
    ];
  }

  /// Every day-document of one device, with its full resource name.
  Future<List<Map<String, dynamic>>> queryByDevice(
      String uid, String deviceId, String token) async {
    final body = {
      'structuredQuery': {
        'from': [
          {'collectionId': 'days'}
        ],
        'where': {
          'fieldFilter': {
            'field': {'fieldPath': 'deviceId'},
            'op': 'EQUAL',
            'value': {'stringValue': deviceId},
          }
        },
      }
    };
    final r = await _send(() => _c.post(
          Uri.parse('$_fs/users/$uid:runQuery'),
          headers: _h(token),
          body: jsonEncode(body),
        ));
    if (r.statusCode < 200 || r.statusCode >= 300) _decode(r); // throws
    final list = jsonDecode(utf8.decode(r.bodyBytes)) as List;
    return <Map<String, dynamic>>[
      for (final item in list)
        if (item is Map && item['document'] != null)
          {
            'name': (item['document'] as Map)['name'] as String,
            'fields': decodeFields(((item['document'] as Map)['fields'] as Map?)
                    ?.cast<String, dynamic>() ??
                <String, dynamic>{}),
          },
    ];
  }

  Future<void> deleteByName(String name, String token) async {
    final r = await _send(() => _c.delete(
          Uri.parse('https://firestore.googleapis.com/v1/$name'),
          headers: _h(token),
        ));
    if (r.statusCode == 404) return;
    _decode(r);
  }

  // ---- helpers -----------------------------------------------------------

  Future<http.Response> _send(Future<http.Response> Function() f) async {
    try {
      return await f().timeout(const Duration(seconds: 25));
    } on TimeoutException {
      throw CloudException(
          'Request timed out. Check your connection and try again.',
          code: 'NETWORK');
    } catch (e) {
      final t = e.toString();
      final denied = t.contains('Operation not permitted') ||
          t.contains('Permission denied') ||
          t.contains('errno = 1,') ||
          t.contains('errno = 13');
      throw CloudException(
        denied
            ? 'The app has no INTERNET permission. Install android_native/AndroidManifest.xml and rebuild.'
            : "Can't reach Firebase: ${t.length > 150 ? t.substring(0, 150) : t}",
        code: 'NETWORK',
      );
    }
  }

  Map<String, dynamic> _decode(http.Response r) {
    dynamic j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes));
    } catch (_) {
      j = null;
    }
    if (j is List && j.isNotEmpty) j = j.first;
    final body = j is Map ? j.cast<String, dynamic>() : <String, dynamic>{};
    if (r.statusCode >= 200 && r.statusCode < 300) return body;

    final err = body['error'];
    final raw = (err is Map ? (err['message'] ?? '') : '').toString();
    final status = err is Map ? err['status']?.toString() : null;
    final first = raw.split(RegExp(r'[ :]')).first;
    final code = _friendly.containsKey(first)
        ? first
        : (status != null && _friendly.containsKey(status)
            ? status
            : (first.isEmpty ? 'HTTP_${r.statusCode}' : first));
    throw CloudException(
        _friendly[code] ??
            (raw.isEmpty ? 'Request failed (${r.statusCode})' : raw),
        code: code);
  }
}

// ---- Firestore value encoding ---------------------------------------------

Map<String, dynamic> encodeFields(Map<String, dynamic> m) =>
    {for (final e in m.entries) e.key: encodeValue(e.value)};

Map<String, dynamic> encodeValue(dynamic v) {
  if (v == null) return {'nullValue': null};
  if (v is String) return {'stringValue': v};
  if (v is bool) return {'booleanValue': v};
  if (v is int) return {'integerValue': '$v'};
  if (v is double) return {'doubleValue': v};
  if (v is DateTime) return {'timestampValue': v.toUtc().toIso8601String()};
  if (v is Map)
    return {
      'mapValue': {'fields': encodeFields(v.cast<String, dynamic>())}
    };
  throw ArgumentError('Unsupported value: $v');
}

dynamic decodeValue(Map<String, dynamic> v) {
  if (v.containsKey('stringValue')) return v['stringValue'];
  if (v.containsKey('integerValue')) return int.parse('${v['integerValue']}');
  if (v.containsKey('doubleValue')) return (v['doubleValue'] as num).toDouble();
  if (v.containsKey('booleanValue')) return v['booleanValue'];
  if (v.containsKey('timestampValue')) return v['timestampValue'];
  if (v.containsKey('mapValue')) {
    final f =
        ((v['mapValue'] as Map)['fields'] as Map?)?.cast<String, dynamic>();
    return decodeFields(f ?? <String, dynamic>{});
  }
  return null;
}

Map<String, dynamic> decodeFields(Map<String, dynamic> f) => {
      for (final e in f.entries)
        e.key: decodeValue((e.value as Map).cast<String, dynamic>()),
    };
