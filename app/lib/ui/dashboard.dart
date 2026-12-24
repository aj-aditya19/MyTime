import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_info.dart';
import '../config.dart';
import '../models/usage_data.dart';
import '../services/android_usage.dart';
import '../services/services.dart';
import '../services/tracker.dart';
import 'apps_page.dart';
import 'overview_page.dart';
import 'settings_dialog.dart';
import 'widgets.dart';

/// App shell: sidebar (desktop) or bottom bar (phone) + the selected page.
class Dashboard extends StatefulWidget {
  const Dashboard({
    super.key,
    required this.services,
    required this.themeMode,
    required this.onThemeChanged,
  });

  final Services services;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> with WidgetsBindingObserver {
  int _page = 0;
  int _days = 1;
  String? _deviceId;
  UsageData? _raw;
  UsageAccess _access = UsageAccess.granted;
  Timer? _timer;

  Services get s => widget.services;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    s.tracker?.dataVersion.addListener(_reload);
    s.sync.status.addListener(_reload);
    s.cloud.addListener(_reload);
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _reload());
    _checkPermission();
    _load(refresh: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    s.tracker?.dataVersion.removeListener(_reload);
    s.sync.status.removeListener(_reload);
    s.cloud.removeListener(_reload);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPermission();
      s.sync.syncNow().then((_) => _load(refresh: true));
    }
  }

  void _reload() => _load();

  Future<void> _checkPermission() async {
    if (!Platform.isAndroid) return;
    final a = await AndroidUsage.access();
    if (mounted) setState(() => _access = a);
  }

  Future<void> _load({bool refresh = false}) async {
    final d = await s.repo.load(_days, refreshRemote: refresh);
    if (!mounted) return;
    setState(() {
      _raw = d;
      if (_deviceId != null && !d.devices.any((x) => x.id == _deviceId)) {
        _deviceId = null;
      }
    });
  }

  Future<void> _refreshAll() async {
    await s.sync.syncNow();
    await _load(refresh: true);
  }

  Future<void> _setCategory(UsageData data, String app, String cat) async {
    await s.repo.setCategory(data, app, cat);
    await _load(refresh: true);
  }

  void _openSettings() {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Settings',
      barrierColor: Colors.black54,
      transitionDuration: Duration.zero,
      pageBuilder: (_, __, ___) => SettingsDialog(services: s),
    );
  }

  @override
  Widget build(BuildContext context) {
    final raw = _raw;
    if (raw == null) {
      return const Scaffold(body: Center(child: Text('Loading...')));
    }
    final data = raw.withDevice(_deviceId);
    final cs = Theme.of(context).colorScheme;

    return LayoutBuilder(builder: (context, c) {
      final phone = c.maxWidth < 700;
      final compact = c.maxWidth < 980;
      final pad = phone ? 14.0 : 28.0;

      final body = Column(
        children: [
          _TopBar(
            phone: phone,
            title: _page == 0 ? 'Overview' : 'Apps',
            days: _days,
            onDaysChanged: (d) {
              setState(() => _days = d);
              _load(refresh: true);
            },
            themeMode: widget.themeMode,
            onThemeChanged: widget.onThemeChanged,
            onSettings: _openSettings,
            onRefresh: _refreshAll,
            syncStatus: s.sync.status,
            signedIn: s.cloud.signedIn,
            onAccount: () {
              if (s.cloud.signedIn) {
                _openSettings();
              } else {
                s.cloud.requireLogin(); // always opens the login screen
              }
            },
          ),
          if (raw.offline)
            _Banner(
              pad: pad,
              icon: Icons.cloud_off_rounded,
              text:
                  "Couldn't reach the cloud. Showing data from this device only.",
            ),
          if (Platform.isAndroid && _access == UsageAccess.notSetUp)
            _Banner(
              pad: pad,
              icon: Icons.build_rounded,
              text:
                  'Android setup incomplete: install MainActivity.kt and AndroidManifest.xml from android_native, then rebuild the app.',
            ),
          if (Platform.isAndroid && _access == UsageAccess.denied)
            _Banner(
              pad: pad,
              icon: Icons.lock_open_rounded,
              text:
                  'Allow "Usage access" so the app can read your screen time.',
              action: 'Allow',
              onAction: AndroidUsage.openSettings,
            ),
          if (!s.cloud.signedIn)
            _Banner(
              pad: pad,
              icon: Icons.sync_rounded,
              text: 'Sign in to sync your PC, phone and Chrome.',
              action: s.cloud.configured ? 'Sign in' : null,
              onAction: s.cloud.configured ? s.cloud.requireLogin : null,
            ),
          if (raw.devices.length > 1)
            _DeviceChips(
              pad: pad,
              devices: raw.devices,
              selected: _deviceId,
              onSelected: (id) => setState(() => _deviceId = id),
            ),
          Expanded(
            child: _page == 0
                ? OverviewPage(data: data)
                : AppsPage(
                    data: data,
                    onCategoryChanged: (app, cat) =>
                        _setCategory(raw, app, cat),
                  ),
          ),
        ],
      );

      if (phone) {
        return Scaffold(
          backgroundColor: cs.surface,
          body: SafeArea(child: body),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _page,
            onDestinationSelected: (i) => setState(() => _page = i),
            destinations: const [
              NavigationDestination(
                  icon: Icon(Icons.dashboard_rounded), label: 'Overview'),
              NavigationDestination(
                  icon: Icon(Icons.apps_rounded), label: 'Apps'),
            ],
          ),
        );
      }

      return Scaffold(
        backgroundColor: cs.surface,
        body: Row(
          children: [
            _Sidebar(
              tracker: s.tracker,
              page: _page,
              compact: compact,
              onSelect: (i) => setState(() => _page = i),
            ),
            Expanded(child: body),
          ],
        ),
      );
    });
  }
}

// ---------------------------------------------------------------------------

class _Banner extends StatelessWidget {
  const _Banner({
    required this.pad,
    required this.icon,
    required this.text,
    this.action,
    this.onAction,
  });
  final double pad;
  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 0, pad, 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: cs.secondaryContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: cs.onSecondaryContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text,
                  style:
                      TextStyle(color: cs.onSecondaryContainer, fontSize: 13)),
            ),
            if (action != null)
              TextButton(onPressed: onAction, child: Text(action!)),
          ],
        ),
      ),
    );
  }
}

class _DeviceChips extends StatelessWidget {
  const _DeviceChips({
    required this.pad,
    required this.devices,
    required this.selected,
    required this.onSelected,
  });
  final double pad;
  final List<DeviceRef> devices;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 0, pad, 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            ChoiceChip(
              label: const Text('All devices'),
              selected: selected == null,
              onSelected: (_) => onSelected(null),
            ),
            for (final d in devices)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: ChoiceChip(
                  avatar: Icon(deviceIcon(d.type), size: 16),
                  label: Text(d.name),
                  selected: selected == d.id,
                  onSelected: (_) => onSelected(d.id),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.phone,
    required this.title,
    required this.days,
    required this.onDaysChanged,
    required this.themeMode,
    required this.onThemeChanged,
    required this.onSettings,
    required this.onRefresh,
    required this.syncStatus,
    required this.signedIn,
    required this.onAccount,
  });

  final bool phone;
  final String title;
  final int days;
  final ValueChanged<int> onDaysChanged;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;
  final VoidCallback onSettings;
  final VoidCallback onRefresh;
  final bool signedIn;
  final VoidCallback onAccount;
  final ValueNotifier<String> syncStatus;

  String _range() {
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

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        ValueListenableBuilder<String>(
          valueListenable: syncStatus,
          builder: (_, st, __) => Text('${_range()}  ·  $st',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
        ),
      ],
    );

    final seg = SegmentedButton<int>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(visualDensity: VisualDensity.compact),
      segments: const [
        ButtonSegment(value: 1, label: Text('Today')),
        ButtonSegment(value: 7, label: Text('7 days')),
        ButtonSegment(value: 30, label: Text('30 days')),
      ],
      selected: {days},
      onSelectionChanged: (v) => onDaysChanged(v.first),
    );

    final actions = [
      IconButton(
          tooltip: 'Sync now',
          icon: const Icon(Icons.sync_rounded),
          onPressed: onRefresh),
      IconButton(
          tooltip: 'Theme: ${themeMode.name}',
          icon: Icon(themeIcon),
          onPressed: () => onThemeChanged(nextTheme)),
      IconButton(
          tooltip: signedIn ? 'Account' : 'Sign in',
          icon: Icon(
              signedIn ? Icons.account_circle_rounded : Icons.login_rounded),
          onPressed: onAccount),
      IconButton(
          tooltip: 'Settings',
          icon: const Icon(Icons.tune_rounded),
          onPressed: onSettings),
    ];

    if (phone) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [Expanded(child: titleBlock), ...actions]),
            const SizedBox(height: 8),
            seg,
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 22, 20, 14),
      child: Row(
        children: [
          Expanded(child: titleBlock),
          seg,
          const SizedBox(width: 8),
          ...actions,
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

  final Tracker? tracker;
  final int page;
  final bool compact;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: compact ? 76 : 232,
      padding:
          EdgeInsets.fromLTRB(compact ? 12 : 16, 24, compact ? 12 : 16, 16),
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
          if (tracker != null) _StatusCard(tracker: tracker!, compact: compact),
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
        child: Container(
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
                  message:
                      app == null ? status : '$status: ${displayName(app)}',
                  child: Icon(Icons.circle, size: 12, color: dot),
                ),
                const SizedBox(height: 8),
                IconButton(
                  tooltip: paused ? 'Resume tracking' : 'Pause tracking',
                  icon: Icon(
                      paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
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
