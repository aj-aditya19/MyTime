import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_info.dart';
import '../models/usage_data.dart';
import '../services/tracker.dart';
import 'apps_page.dart';
import 'overview_page.dart';
import 'settings_dialog.dart';

/// App shell: sidebar + top bar + the selected page.
class Dashboard extends StatefulWidget {
  const Dashboard({
    super.key,
    required this.tracker,
    required this.themeMode,
    required this.onThemeChanged,
  });

  final Tracker tracker;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  final _fmt = DateFormat('yyyy-MM-dd');
  int _page = 0;
  int _days = 1;
  UsageData _data =
      UsageData(days: 1, totals: const {}, daily: const {}, overrides: const {});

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
      _data = UsageData(
          days: _days, totals: totals, daily: daily, overrides: overrides);
    });
  }

  Future<void> _setCategory(String app, String category) async {
    await widget.tracker.db.setCategory(app, category);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      body: LayoutBuilder(builder: (context, c) {
        final compact = c.maxWidth < 980;
        return Row(
          children: [
            _Sidebar(
              tracker: widget.tracker,
              page: _page,
              compact: compact,
              onSelect: (i) => setState(() => _page = i),
            ),
            Expanded(
              child: Column(
                children: [
                  _TopBar(
                    title: _page == 0 ? 'Overview' : 'Apps',
                    days: _days,
                    onDaysChanged: (d) {
                      setState(() => _days = d);
                      _load();
                    },
                    themeMode: widget.themeMode,
                    onThemeChanged: widget.onThemeChanged,
                    onSettings: () => showDialog(
                      context: context,
                      builder: (_) => SettingsDialog(tracker: widget.tracker),
                    ),
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: KeyedSubtree(
                        key: ValueKey(_page),
                        child: _page == 0
                            ? OverviewPage(data: _data)
                            : AppsPage(
                                data: _data,
                                onCategoryChanged: _setCategory,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      }),
    );
  }
}

// ---------------------------------------------------------------------------

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.days,
    required this.onDaysChanged,
    required this.themeMode,
    required this.onThemeChanged,
    required this.onSettings,
  });

  final String title;
  final int days;
  final ValueChanged<int> onDaysChanged;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;
  final VoidCallback onSettings;

  String _subtitle() {
    final now = DateTime.now();
    if (days == 1) return DateFormat('EEEE, d MMMM').format(now);
    final from = now.subtract(Duration(days: days - 1));
    return '${DateFormat('d MMM').format(from)} - ${DateFormat('d MMM').format(now)}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final themeIcon = switch (themeMode) {
      ThemeMode.light => Icons.light_mode_rounded,
      ThemeMode.dark => Icons.dark_mode_rounded,
      ThemeMode.system => Icons.brightness_auto_rounded,
    };
    final nextTheme = switch (themeMode) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 22, 20, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(_subtitle(), style: TextStyle(color: cs.onSurfaceVariant)),
              ],
            ),
          ),
          SegmentedButton<int>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(visualDensity: VisualDensity.compact),
            segments: const [
              ButtonSegment(value: 1, label: Text('Today')),
              ButtonSegment(value: 7, label: Text('7 days')),
              ButtonSegment(value: 30, label: Text('30 days')),
            ],
            selected: {days},
            onSelectionChanged: (s) => onDaysChanged(s.first),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Theme: ${themeMode.name}',
            icon: Icon(themeIcon),
            onPressed: () => onThemeChanged(nextTheme),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.tune_rounded),
            onPressed: onSettings,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.tracker,
    required this.page,
    required this.compact,
    required this.onSelect,
  });

  final Tracker tracker;
  final int page;
  final bool compact;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: compact ? 76 : 232,
      padding: EdgeInsets.fromLTRB(compact ? 12 : 16, 24, compact ? 12 : 16, 16),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        border: Border(
            right: BorderSide(color: cs.outlineVariant.withOpacity(0.5))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment:
                compact ? MainAxisAlignment.center : MainAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                      colors: [cs.primary, cs.tertiary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.timelapse_rounded, color: cs.onPrimary),
              ),
              if (!compact) ...[
                const SizedBox(width: 12),
                const Text('Time Tracker',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ],
            ],
          ),
          const SizedBox(height: 28),
          _NavTile(
              icon: Icons.dashboard_rounded,
              label: 'Overview',
              selected: page == 0,
              compact: compact,
              onTap: () => onSelect(0)),
          const SizedBox(height: 6),
          _NavTile(
              icon: Icons.apps_rounded,
              label: 'Apps',
              selected: page == 1,
              compact: compact,
              onTap: () => onSelect(1)),
          const Spacer(),
          _StatusCard(tracker: tracker, compact: compact),
        ],
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = selected ? cs.onPrimaryContainer : cs.onSurfaceVariant;
    final tile = Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 46,
          padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 14),
          decoration: BoxDecoration(
            color: selected ? cs.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment:
                compact ? MainAxisAlignment.center : MainAxisAlignment.start,
            children: [
              Icon(icon, color: fg, size: 22),
              if (!compact) ...[
                const SizedBox(width: 12),
                Text(label,
                    style: TextStyle(
                        color: fg,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500)),
              ],
            ],
          ),
        ),
      ),
    );
    return compact ? Tooltip(message: label, child: tile) : tile;
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.tracker, required this.compact});
  final Tracker tracker;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ValueListenableBuilder<bool>(
      valueListenable: tracker.paused,
      builder: (_, paused, __) => ValueListenableBuilder<String?>(
        valueListenable: tracker.currentApp,
        builder: (_, app, __) {
          final String status;
          final Color dot;
          if (paused) {
            status = 'Paused';
            dot = Colors.orange;
          } else if (app == null) {
            status = 'Idle';
            dot = cs.outline;
          } else {
            status = 'Tracking';
            dot = Colors.green;
          }

          if (compact) {
            return Column(
              children: [
                Tooltip(
                  message: app == null ? status : '$status: ${displayName(app)}',
                  child: Icon(Icons.circle, size: 12, color: dot),
                ),
                const SizedBox(height: 8),
                IconButton(
                  tooltip: paused ? 'Resume tracking' : 'Pause tracking',
                  icon: Icon(paused
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded),
                  onPressed: () => tracker.setPaused(!paused),
                ),
              ],
            );
          }

          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withOpacity(0.6),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.circle, size: 10, color: dot),
                    const SizedBox(width: 8),
                    Text(status,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  app == null ? 'Waiting for activity' : displayName(app),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () => tracker.setPaused(!paused),
                    icon: Icon(paused
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded),
                    label: Text(paused ? 'Resume' : 'Pause'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
