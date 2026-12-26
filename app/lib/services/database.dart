import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class UsageDb {
  UsageDb._(this._db);
  final Database _db;

  static Future<UsageDb> open() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await getApplicationSupportDirectory();
    final path = p.join(dir.path, 'usage.db');
    final db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
            'CREATE TABLE usage(day TEXT, app TEXT, seconds INTEGER, PRIMARY KEY(day, app))');
        await db.execute(
            'CREATE TABLE categories(app TEXT PRIMARY KEY, category TEXT)');
        await db
            .execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)');
      },
    );
    return UsageDb._(db);
  }

  // ---- usage -------------------------------------------------------------

  Future<void> addSeconds(String day, String app, int seconds) async {
    final n = await _db.rawUpdate(
      'UPDATE usage SET seconds = seconds + ? WHERE day = ? AND app = ?',
      [seconds, day, app],
    );
    if (n == 0) {
      await _db.insert('usage', {'day': day, 'app': app, 'seconds': seconds});
    }
  }

  /// app -> total seconds between two yyyy-MM-dd days (inclusive).
  Future<Map<String, int>> totalsBetween(String from, String to) async {
    final rows = await _db.rawQuery(
      'SELECT app, SUM(seconds) AS s FROM usage WHERE day BETWEEN ? AND ? GROUP BY app',
      [from, to],
    );
    return {for (final r in rows) r['app'] as String: (r['s'] as int?) ?? 0};
  }

  /// day -> total seconds between two yyyy-MM-dd days (inclusive).
  Future<Map<String, int>> dailyTotals(String from, String to) async {
    final rows = await _db.rawQuery(
      'SELECT day, SUM(seconds) AS s FROM usage WHERE day BETWEEN ? AND ? GROUP BY day',
      [from, to],
    );
    return {for (final r in rows) r['day'] as String: (r['s'] as int?) ?? 0};
  }

  Future<List<Map<String, Object?>>> rowsBetween(String from, String to) =>
      _db.query('usage', where: 'day BETWEEN ? AND ?', whereArgs: [from, to]);

  Future<List<String>> allDays() async {
    final rows =
        await _db.rawQuery('SELECT DISTINCT day FROM usage ORDER BY day');
    return [for (final r in rows) r['day'] as String];
  }

  Future<Map<String, int>> appsForDay(String day) async {
    final rows = await _db.query('usage', where: 'day = ?', whereArgs: [day]);
    return {
      for (final r in rows) r['app'] as String: (r['seconds'] as int?) ?? 0
    };
  }

  // ---- tracker lock ------------------------------------------------------

  /// Only one running copy of the app may record time. Returns true when
  /// [pid] is that copy. A copy silent for 15 seconds loses its turn.
  Future<bool> claimTracker(int pid) => _db.transaction((txn) async {
        final rows = await txn
            .query('settings', where: 'key = ?', whereArgs: ['tracker_owner']);
        final now = DateTime.now().millisecondsSinceEpoch;
        if (rows.isNotEmpty) {
          final parts = '${rows.first['value']}'.split('|');
          final owner = int.tryParse(parts.first);
          final seen = int.tryParse(parts.last) ?? 0;
          if (owner != pid && now - seen < 15000) return false;
        }
        await txn.insert(
          'settings',
          {'key': 'tracker_owner', 'value': '$pid|$now'},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        return true;
      }, exclusive: true);

  Future<void> releaseTracker(int pid) async {
    await _db.delete('settings',
        where: 'key = ? AND value LIKE ?',
        whereArgs: ['tracker_owner', '$pid|%']);
  }

  // ---- categories --------------------------------------------------------

  Future<Map<String, String>> categoryOverrides() async {
    final rows = await _db.query('categories');
    return {
      for (final r in rows) r['app'] as String: r['category'] as String,
    };
  }

  Future<void> setCategory(String app, String category) async {
    await _db.insert(
      'categories',
      {'app': app, 'category': category},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ---- settings ----------------------------------------------------------

  Future<void> deleteSetting(String key) async {
    await _db.delete('settings', where: 'key = ?', whereArgs: [key]);
  }

  Future<String?> getSetting(String key) async {
    final rows =
        await _db.query('settings', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setSetting(String key, String value) async {
    await _db.insert(
      'settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
