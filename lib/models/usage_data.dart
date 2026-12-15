import '../app_info.dart';

/// Snapshot of usage for the selected date range.
class UsageData {
  UsageData({
    required this.days,
    required this.totals,
    required this.daily,
    required this.overrides,
  });

  final int days;
  final Map<String, int> totals; // exe -> seconds
  final Map<String, int> daily; // yyyy-MM-dd -> seconds
  final Map<String, String> overrides; // exe -> user category

  late final List<MapEntry<String, int>> apps =
      (totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value)));

  late final int total = apps.fold<int>(0, (s, e) => s + e.value);

  String catOf(String app) => overrides[app] ?? defaultCategory(app);

  late final List<MapEntry<String, int>> cats = () {
    final m = <String, int>{};
    for (final e in apps) {
      final c = catOf(e.key);
      m[c] = (m[c] ?? 0) + e.value;
    }
    return m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }();
}
