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
    size: const Size(1100, 760),
    minimumSize: const Size(820, 600),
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

  runApp(TimeTrackerApp(tracker: tracker));
}

class TimeTrackerApp extends StatefulWidget {
  const TimeTrackerApp({super.key, required this.tracker});
  final Tracker tracker;

  @override
  State<TimeTrackerApp> createState() => _TimeTrackerAppState();
}

class _TimeTrackerAppState extends State<TimeTrackerApp>
    with WindowListener, TrayListener {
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

  Future<void> _initTray() async {
    await trayManager.setIcon('assets/tray_icon.ico');
    await trayManager.setToolTip('Time Tracker');
    await _updateTrayMenu();
  }

  Future<void> _updateTrayMenu() async {
    final paused = widget.tracker.paused.value;
    await trayManager.setContextMenu(Menu(items: [
      MenuItem(key: 'show', label: 'Open dashboard'),
      MenuItem(key: 'toggle', label: paused ? 'Resume tracking' : 'Pause tracking'),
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
    const seed = Color(0xFF4F46E5);
    return MaterialApp(
      title: 'Time Tracker',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme:
            ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
      ),
      home: Dashboard(tracker: widget.tracker),
    );
  }
}
