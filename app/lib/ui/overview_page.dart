import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_info.dart';
import '../models/usage_data.dart';
import 'widgets.dart';

class OverviewPage extends StatelessWidget {
  const OverviewPage({super.key, required this.data});
  final UsageData data;

  @override
  Widget build(BuildContext context) {
    if (data.apps.isEmpty) return const _EmptyState();
    final pad = MediaQuery.of(context).size.width < 700 ? 14.0 : 28.0;

    return ListView(
      padding: EdgeInsets.fromLTRB(pad, 8, pad, 28),
      children: [
        _Hero(data: data),
        const SizedBox(height: 16),
        if (data.devices.length > 1) ...[
          _DevicesPanel(data: data),
          const SizedBox(height: 16),
        ],
        if (data.deviceId == null && data.hasWindows && data.websites.isNotEmpty) ...[
          _WebsitesPanel(data: data),
          const SizedBox(height: 16),
        ],
        LayoutBuilder(builder: (context, c) {
          final donut = _CategoryDonut(data: data);
          final top = _TopApps(data: data);
          if (c.maxWidth >= 860) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: donut),
                const SizedBox(width: 16),
                Expanded(child: top),
              ],
            );
          }
          return Column(children: [donut, const SizedBox(height: 16), top]);
        }),
        if (data.apps.length >= 2) ...[
          const SizedBox(height: 16),
          _HeadToHead(data: data),
        ],
        if (data.days > 1) ...[
          const SizedBox(height: 16),
          _DailyChart(data: data),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.hourglass_empty_rounded, size: 56, color: cs.outline),
          const SizedBox(height: 16),
          Text('Nothing tracked yet',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text('Keep the app running and use your PC for a minute.',
              style: TextStyle(color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _Hero extends StatelessWidget {
  const _Hero({required this.data});
  final UsageData data;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final on = cs.onPrimary;
    final h = data.total ~/ 3600;
    final m = (data.total % 3600) ~/ 60;
    final top = data.apps.first;
    final label =
        data.days == 1 ? 'Screen time today' : 'Screen time, last ${data.days} days';

    final big = TextStyle(
        color: on, fontSize: 56, fontWeight: FontWeight.w800, height: 1.05);
    final small = TextStyle(
        color: on.withOpacity(0.85), fontSize: 24, fontWeight: FontWeight.w600);

    final segments = <Widget>[];
    for (var i = 0; i < data.cats.length; i++) {
      final c = data.cats[i];
      if (i > 0) segments.add(const SizedBox(width: 3));
      segments.add(Expanded(
        flex: c.value < 1 ? 1 : c.value,
        child: Container(color: categoryColor(c.key)),
      ));
    }

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [cs.primary, Color.lerp(cs.primary, cs.tertiary, 0.65)!],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  color: on.withOpacity(0.85),
                  fontSize: 14,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text.rich(TextSpan(children: [
            if (h > 0) ...[
              TextSpan(text: '$h', style: big),
              TextSpan(text: 'h  ', style: small),
            ],
            TextSpan(text: '$m', style: big),
            TextSpan(text: 'm', style: small),
          ])),
          const SizedBox(height: 6),
          Text('Most used: ${displayName(top.key)} · ${fmtDuration(top.value)}',
              style: TextStyle(color: on.withOpacity(0.9), fontSize: 14)),
          const SizedBox(height: 22),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(height: 12, child: Row(children: segments)),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 20,
            runSpacing: 6,
            children: [
              for (final c in data.cats)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                        color: categoryColor(c.key), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Text('${c.key}  ${fmtDuration(c.value)}',
                      style: TextStyle(color: on.withOpacity(0.92), fontSize: 13)),
                ]),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _CategoryDonut extends StatelessWidget {
  const _CategoryDonut({required this.data});
  final UsageData data;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    final chart = SizedBox(
      width: 190,
      height: 190,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              sectionsSpace: 3,
              centerSpaceRadius: 58,
              startDegreeOffset: -90,
              sections: [
                for (final c in data.cats)
                  PieChartSectionData(
                    value: c.value.toDouble(),
                    color: categoryColor(c.key),
                    radius: 22,
                    showTitle: false,
                  ),
              ],
            ),
            duration: Duration.zero,
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(fmtDuration(data.total),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              Text('total',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            ],
          ),
        ],
      ),
    );

    final legend = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final c in data.cats)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Icon(categoryIcon(c.key), size: 18, color: categoryColor(c.key)),
                const SizedBox(width: 10),
                Expanded(child: Text(c.key)),
                Text(
                  '${(c.value * 100 / data.total).round()}%',
                  style: TextStyle(
                      color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
      ],
    );

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('By category'),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, c) {
            if (c.maxWidth >= 400) {
              return Row(
                children: [chart, const SizedBox(width: 20), Expanded(child: legend)],
              );
            }
            return Column(children: [chart, const SizedBox(height: 12), legend]);
          }),
        ],
      ),
    );
  }
}

class _DevicesPanel extends StatelessWidget {
  const _DevicesPanel({required this.data});
  final UsageData data;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final total = data.deviceTotals.values.fold<int>(0, (a, b) => b > a ? b : a);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('By device'),
          const SizedBox(height: 10),
          for (final d in data.devices)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(deviceIcon(d.type), size: 22, color: cs.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                  d.type == 'chrome' && data.hasWindows
                                      ? '${d.name} (websites)'
                                      : d.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                            ),
                            Text(fmtDuration(data.deviceTotals[d.id] ?? 0),
                                style: TextStyle(color: cs.onSurfaceVariant)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            minHeight: 6,
                            value: total == 0
                                ? 0
                                : (data.deviceTotals[d.id] ?? 0) / total,
                            color: cs.primary,
                            backgroundColor: cs.primary.withOpacity(0.15),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _TopApps extends StatelessWidget {
  const _TopApps({required this.data});
  final UsageData data;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final top = data.apps.take(6).toList();
    final max = top.first.value.toDouble();
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Top apps'),
          const SizedBox(height: 12),
          for (final e in top)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  AppAvatar(
                      app: e.key,
                      color: categoryColor(data.catOf(e.key)),
                      size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(displayName(e.key),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                            ),
                            Text(fmtDuration(e.value),
                                style: TextStyle(color: cs.onSurfaceVariant)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            minHeight: 6,
                            value: max == 0 ? 0 : e.value / max,
                            color: categoryColor(data.catOf(e.key)),
                            backgroundColor:
                                categoryColor(data.catOf(e.key)).withOpacity(0.15),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// Compare any two apps. Defaults to Chrome vs VS Code when both exist.
class _HeadToHead extends StatefulWidget {
  const _HeadToHead({required this.data});
  final UsageData data;

  @override
  State<_HeadToHead> createState() => _HeadToHeadState();
}

class _HeadToHeadState extends State<_HeadToHead> {
  String? _a;
  String? _b;

  List<String> _defaults(List<String> names) {
    String? find(String lower) {
      for (final n in names) {
        if (n.toLowerCase() == lower) return n;
      }
      return null;
    }

    final code = find('code.exe');
    final chrome = find('chrome.exe');
    if (code != null && chrome != null) return [code, chrome];
    return [names[0], names[1]];
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final data = widget.data;
    final names = data.apps.map((e) => e.key).toList();
    final defaults = _defaults(names);
    final a = (_a != null && data.totals.containsKey(_a)) ? _a! : defaults[0];
    final b = (_b != null && data.totals.containsKey(_b)) ? _b! : defaults[1];
    final ta = data.totals[a] ?? 0;
    final tb = data.totals[b] ?? 0;
    final sum = ta + tb;
    final pa = sum == 0 ? 50 : (ta * 100 / sum).round();
    final colorA = cs.primary;
    final colorB = cs.tertiary;

    Widget picker(String value, ValueChanged<String?> onChanged, Color color) {
      return DropdownButton<String>(
        value: value,
        isDense: true,
        underline: const SizedBox.shrink(),
        borderRadius: BorderRadius.circular(12),
        style: TextStyle(
            color: color, fontWeight: FontWeight.w700, fontSize: 16),
        items: [
          for (final n in names)
            DropdownMenuItem(
              value: n,
              child: Text(displayName(n),
                  style: TextStyle(color: cs.onSurface, fontSize: 14)),
            ),
        ],
        selectedItemBuilder: (_) => [
          for (final n in names)
            Text(displayName(n), style: TextStyle(color: color)),
        ],
        onChanged: onChanged,
      );
    }

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Head to head'),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    picker(a, (v) => setState(() => _a = v), colorA),
                    const SizedBox(height: 2),
                    Text(fmtDuration(ta),
                        style: const TextStyle(
                            fontSize: 26, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              Text('vs',
                  style: TextStyle(
                      color: cs.outline, fontWeight: FontWeight.w700)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    picker(b, (v) => setState(() => _b = v), colorB),
                    const SizedBox(height: 2),
                    Text(fmtDuration(tb),
                        style: const TextStyle(
                            fontSize: 26, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 14,
              child: Row(
                children: [
                  Expanded(
                      flex: pa < 1 ? 1 : pa, child: Container(color: colorA)),
                  const SizedBox(width: 3),
                  Expanded(
                      flex: (100 - pa) < 1 ? 1 : (100 - pa),
                      child: Container(color: colorB)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('$pa%', style: TextStyle(color: cs.onSurfaceVariant)),
              Text('${100 - pa}%', style: TextStyle(color: cs.onSurfaceVariant)),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _DailyChart extends StatelessWidget {
  const _DailyChart({required this.data});
  final UsageData data;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fmt = DateFormat('yyyy-MM-dd');
    final now = DateTime.now();
    final days = [
      for (var i = data.days - 1; i >= 0; i--) now.subtract(Duration(days: i)),
    ];

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Per day'),
          const SizedBox(height: 16),
          SizedBox(
            height: 200,
            child: BarChart(BarChartData(
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                leftTitles:
                    const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                topTitles:
                    const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles:
                    const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 28,
                    getTitlesWidget: (value, meta) {
                      final i = value.toInt();
                      if (i < 0 || i >= days.length) {
                        return const SizedBox.shrink();
                      }
                      if (data.days > 7 && i % 5 != 0) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          DateFormat(data.days > 7 ? 'd MMM' : 'E')
                              .format(days[i]),
                          style: TextStyle(
                              fontSize: 11, color: cs.onSurfaceVariant),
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
                    const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < days.length; i++)
                  BarChartGroupData(x: i, barRods: [
                    BarChartRodData(
                      toY: (data.daily[fmt.format(days[i])] ?? 0) / 3600.0,
                      width: data.days > 7 ? 8 : 26,
                      color: i == days.length - 1
                          ? cs.primary
                          : cs.primary.withOpacity(0.45),
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(6)),
                    ),
                  ]),
              ],
            ), duration: Duration.zero),
          ),
        ],
      ),
    );
  }
}

class _WebsitesPanel extends StatelessWidget {
  const _WebsitesPanel({required this.data});
  final UsageData data;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final top = data.websites.take(8).toList();
    final max = top.first.value.toDouble();
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Top websites'),
          const SizedBox(height: 4),
          Text('Part of your browser time above, so it is not counted twice.',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(height: 10),
          for (final e in top)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(e.key,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      Text(fmtDuration(e.value),
                          style: TextStyle(color: cs.onSurfaceVariant)),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      minHeight: 6,
                      value: max == 0 ? 0 : e.value / max,
                      color: categoryColor('Browsing'),
                      backgroundColor: categoryColor('Browsing').withOpacity(0.15),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
