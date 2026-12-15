import 'dart:io';

import 'package:flutter/material.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'services/database.dart';
import 'services/tracker.dart';
import 'ui/dashboard.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final startHidden = args.contains('--autostart');

  await windowManager.ensureInitialized();
  await windowManager.setPreventClose(true); // close button hides to tray
  final options = WindowOptions(
    size: const Size(1180, 800),
    minimumSize: const Size(860, 620),
    center: true,
    title: 'Time Tracker',
  );
  await windowManager.waitUntilReadyToShow(options, () async {
    if (startHidden) {
      await windowManager.hide();
    } else {
      await windowManager.show();
      await windowManager.focus();
    }
  });

  final info = await PackageInfo.fromPlatform();
  launchAtStartup.setup(
    appName: info.appName,
    appPath: Platform.resolvedExecutable,
    args: ['--autostart'],
  );

  final db = await UsageDb.open();
  final tracker = Tracker(db);
  await tracker.start();

  final savedTheme = await db.getSetting('theme');
  final initialTheme = ThemeMode.values.firstWhere(
    (m) => m.name == savedTheme,
    orElse: () => ThemeMode.system,
  );

  runApp(TimeTrackerApp(tracker: tracker, initialThemeMode: initialTheme));
}

class TimeTrackerApp extends StatefulWidget {
  const TimeTrackerApp({
    super.key,
    required this.tracker,
    required this.initialThemeMode,
  });

  final Tracker tracker;
  final ThemeMode initialThemeMode;

  @override
  State<TimeTrackerApp> createState() => _TimeTrackerAppState();
}

class _TimeTrackerAppState extends State<TimeTrackerApp>
    with WindowListener, TrayListener {
  late ThemeMode _themeMode = widget.initialThemeMode;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    trayManager.addListener(this);
    widget.tracker.paused.addListener(_updateTrayMenu);
    _initTray();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    trayManager.removeListener(this);
    widget.tracker.paused.removeListener(_updateTrayMenu);
    super.dispose();
  }

  // ---- theme -------------------------------------------------------------

  Future<void> _setThemeMode(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    await widget.tracker.db.setSetting('theme', mode.name);
  }

  ThemeData _buildTheme(Brightness brightness) {
    const seed = Color(0xFF4F46E5);
    final cs = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    return ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      fontFamily: 'Segoe UI',
      scaffoldBackgroundColor: cs.surface,
      dividerColor: cs.outlineVariant,
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: cs.outlineVariant.withOpacity(0.6)),
        backgroundColor: Colors.transparent,
        selectedColor: cs.primaryContainer,
      ),
      popupMenuTheme: PopupMenuThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        color: cs.surfaceContainerHigh,
      ),
      scrollbarTheme: ScrollbarThemeData(
        radius: const Radius.circular(8),
        thumbColor: WidgetStatePropertyAll(cs.outline.withOpacity(0.4)),
      ),
    );
  }

  // ---- tray --------------------------------------------------------------

  Future<void> _initTray() async {
    await trayManager.setIcon('assets/tray_icon.ico');
    await trayManager.setToolTip('Time Tracker');
    await _updateTrayMenu();
  }

  Future<void> _updateTrayMenu() async {
    final paused = widget.tracker.paused.value;
    await trayManager.setContextMenu(Menu(items: [
      MenuItem(key: 'show', label: 'Open dashboard'),
      MenuItem(
          key: 'toggle', label: paused ? 'Resume tracking' : 'Pause tracking'),
      MenuItem.separator(),
      MenuItem(key: 'quit', label: 'Quit'),
    ]));
  }

  // ---- window / tray events ---------------------------------------------

  @override
  void onWindowClose() async {
    await windowManager.hide(); // keep tracking in the tray
  }

  @override
  void onTrayIconMouseDown() async {
    await windowManager.show();
    await windowManager.focus();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) async {
    switch (menuItem.key) {
      case 'show':
        await windowManager.show();
        await windowManager.focus();
        break;
      case 'toggle':
        await widget.tracker.setPaused(!widget.tracker.paused.value);
        break;
      case 'quit':
        await widget.tracker.dispose();
        await trayManager.destroy();
        await windowManager.destroy();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Time Tracker',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      home: Dashboard(
        tracker: widget.tracker,
        themeMode: _themeMode,
        onThemeChanged: _setThemeMode,
      ),
    );
  }
}
