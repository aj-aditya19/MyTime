import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_info.dart';
import '../services/tracker.dart';
import 'settings_dialog.dart';

class Dashboard extends StatefulWidget {
  const Dashboard({super.key, required this.tracker});
  final Tracker tracker;

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  final _fmt = DateFormat('yyyy-MM-dd');
  int _days = 1;
  Map<String, int> _totals = {};
  Map<String, int> _daily = {};
  Map<String, String> _overrides = {};

  @override
  void initState() {
    super.initState();
    widget.tracker.dataVersion.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.tracker.dataVersion.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final from = now.subtract(Duration(days: _days - 1));
    final db = widget.tracker.db;
    final totals = await db.totalsBetween(_fmt.format(from), _fmt.format(now));
    final daily = await db.dailyTotals(_fmt.format(from), _fmt.format(now));
    final overrides = await db.categoryOverrides();
    if (!mounted) return;
    setState(() {
      _totals = totals;
      _daily = daily;
      _overrides = overrides;
    });
  }

  String _catOf(String app) => _overrides[app] ?? defaultCategory(app);

  @override
  Widget build(BuildContext context) {
    final apps = _totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = apps.fold<int>(0, (s, e) => s + e.value);

    final catTotals = <String, int>{};
    for (final e in apps) {
      final c = _catOf(e.key);
      catTotals[c] = (catTotals[c] ?? 0) + e.value;
    }
    final cats = catTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            _header(context),
            const SizedBox(height: 16),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('Today')),
                ButtonSegment(value: 7, label: Text('7 days')),
                ButtonSegment(value: 30, label: Text('30 days')),
              ],
              selected: {_days},
              onSelectionChanged: (s) {
                setState(() => _days = s.first);
                _load();
              },
            ),
            const SizedBox(height: 16),
            if (apps.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 80),
                child: Center(
                  child: Text(
                      'No data yet - keep the app running and use your PC for a minute.'),
                ),
              )
            else ...[
              _statRow(total, apps, cats),
              const SizedBox(height: 16),
              _chartsRow(apps, cats),
              if (_days > 1) ...[
                const SizedBox(height: 16),
                _dailyCard(),
              ],
              const SizedBox(height: 16),
              _appList(apps),
            ],
          ],
        ),
      ),
    );
  }

  // ---- header ------------------------------------------------------------

  Widget _header(BuildContext context) {
    return Row(
      children: [
        Text('Time Tracker',
            style: Theme.of(context)
                .textTheme
                .headlineMedium
                ?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(width: 16),
        ValueListenableBuilder<bool>(
          valueListenable: widget.tracker.paused,
          builder: (_, paused, __) => ValueListenableBuilder<String?>(
            valueListenable: widget.tracker.currentApp,
            builder: (_, app, __) {
              final label = paused
                  ? 'Paused'
                  : app == null
                      ? 'Idle'
                      : 'Now: ${displayName(app)}';
              return Chip(
                avatar: Icon(
                  paused
                      ? Icons.pause_circle
                      : app == null
                          ? Icons.bedtime
                          : Icons.fiber_manual_record,
                  size: 16,
                  color: paused || app == null ? Colors.grey : Colors.green,
                ),
                label: Text(label),
              );
            },
          ),
        ),
        const Spacer(),
        ValueListenableBuilder<bool>(
          valueListenable: widget.tracker.paused,
          builder: (_, paused, __) => IconButton(
            tooltip: paused ? 'Resume tracking' : 'Pause tracking',
            icon: Icon(paused ? Icons.play_arrow : Icons.pause),
            onPressed: () => widget.tracker.setPaused(!paused),
          ),
        ),
        IconButton(
          tooltip: 'Settings',
          icon: const Icon(Icons.settings),
          onPressed: () => showDialog(
            context: context,
            builder: (_) => SettingsDialog(tracker: widget.tracker),
          ),
        ),
      ],
    );
  }

  // ---- stats -------------------------------------------------------------

  Widget _statRow(int total, List<MapEntry<String, int>> apps,
      List<MapEntry<String, int>> cats) {
    return Row(
      children: [
        Expanded(
            child: _StatCard(
                icon: Icons.timer_outlined,
                label: 'Total tracked',
                value: fmtDuration(total))),
        const SizedBox(width: 12),
        Expanded(
            child: _StatCard(
                icon: Icons.apps,
                label: 'Top app',
                value:
                    '${displayName(apps.first.key)} - ${fmtDuration(apps.first.value)}')),
        const SizedBox(width: 12),
        Expanded(
            child: _StatCard(
                icon: Icons.category_outlined,
                label: 'Top category',
                value: '${cats.first.key} - ${fmtDuration(cats.first.value)}')),
      ],
    );
  }

  // ---- charts ------------------------------------------------------------

  Widget _chartsRow(List<MapEntry<String, int>> apps,
      List<MapEntry<String, int>> cats) {
    final pie = _card(
      title: 'By category',
      child: SizedBox(
        height: 260,
        child: Row(
          children: [
            Expanded(
              child: PieChart(PieChartData(
                sectionsSpace: 2,
                centerSpaceRadius: 40,
                sections: [
                  for (final c in cats)
                    PieChartSectionData(
                      value: c.value.toDouble(),
                      color: categoryColor(c.key),
                      radius: 60,
                      title: '',
                    ),
                ],
              )),
            ),
            const SizedBox(width: 12),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final c in cats)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                                color: categoryColor(c.key),
                                shape: BoxShape.circle)),
                        const SizedBox(width: 8),
                        Text('${c.key}  ${fmtDuration(c.value)}'),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );

    final top = apps.take(6).toList();
    final bars = _card(
      title: 'Top apps',
      child: SizedBox(
        height: 260,
        child: BarChart(BarChartData(
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                getTitlesWidget: (value, meta) {
                  final i = value.toInt();
                  if (i < 0 || i >= top.length) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      displayName(top[i].key),
                      style: const TextStyle(fontSize: 11),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                },
              ),
            ),
          ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(
                fmtDuration((rod.toY * 3600).round()),
                const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < top.length; i++)
              BarChartGroupData(x: i, barRods: [
                BarChartRodData(
                  toY: top[i].value / 3600.0,
                  width: 28,
                  color: categoryColor(_catOf(top[i].key)),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                ),
              ]),
          ],
        )),
      ),
    );

    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth >= 900) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: pie),
            const SizedBox(width: 12),
            Expanded(child: bars),
          ],
        );
      }
      return Column(children: [pie, const SizedBox(height: 12), bars]);
    });
  }

  Widget _dailyCard() {
    final now = DateTime.now();
    final days = [
      for (var i = _days - 1; i >= 0; i--) now.subtract(Duration(days: i)),
    ];
    return _card(
      title: 'Per day',
      child: SizedBox(
        height: 200,
        child: BarChart(BarChartData(
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 28,
                getTitlesWidget: (value, meta) {
                  final i = value.toInt();
                  if (i < 0 || i >= days.length) return const SizedBox.shrink();
                  if (_days > 7 && i % 5 != 0) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(DateFormat(_days > 7 ? 'd MMM' : 'E')
                        .format(days[i]),
                        style: const TextStyle(fontSize: 11)),
                  );
                },
              ),
            ),
          ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(
                fmtDuration((rod.toY * 3600).round()),
                const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < days.length; i++)
              BarChartGroupData(x: i, barRods: [
                BarChartRodData(
                  toY: (_daily[_fmt.format(days[i])] ?? 0) / 3600.0,
                  width: _days > 7 ? 8 : 24,
                  color: Theme.of(context).colorScheme.primary,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                ),
              ]),
          ],
        )),
      ),
    );
  }

  // ---- app list ----------------------------------------------------------

  Widget _appList(List<MapEntry<String, int>> apps) {
    final max = apps.first.value.toDouble();
    return _card(
      title: 'All apps',
      child: Column(
        children: [
          for (final e in apps)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 190,
                    child: Text(displayName(e.key),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w500)),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        minHeight: 10,
                        value: max == 0 ? 0 : e.value / max,
                        color: categoryColor(_catOf(e.key)),
                        backgroundColor:
                            Theme.of(context).colorScheme.surfaceContainerHighest,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 80,
                    child: Text(fmtDuration(e.value), textAlign: TextAlign.right),
                  ),
                  const SizedBox(width: 12),
                  PopupMenuButton<String>(
                    tooltip: 'Change category',
                    onSelected: (c) async {
                      await widget.tracker.db.setCategory(e.key, c);
                      _load();
                    },
                    itemBuilder: (_) => [
                      for (final c in categories)
                        PopupMenuItem(value: c, child: Text(c)),
                    ],
                    child: Chip(
                      visualDensity: VisualDensity.compact,
                      avatar: CircleAvatar(
                          radius: 5, backgroundColor: categoryColor(_catOf(e.key))),
                      label: Text(_catOf(e.key)),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _card({required String title, required Widget child}) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard(
      {required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, size: 28, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 2),
                  Text(value,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
