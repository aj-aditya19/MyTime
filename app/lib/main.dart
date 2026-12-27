import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'cloud/cloud_service.dart';
import 'cloud/firebase_rest.dart';
import 'config.dart';
import 'data/repository.dart';
import 'services/database.dart';
import 'services/device.dart';
import 'services/services.dart';
import 'services/sync_service.dart';
import 'services/tracker.dart';
import 'ui/dashboard.dart';
import 'ui/login_page.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final desktop = Platform.isWindows;
  final startHidden = args.contains('--autostart');

  // A second copy of the app (e.g. an old one still hidden in the tray) would
  // write the same data again under another id. Allow only one instance.
  if (desktop && !kDebugMode && !await _acquireSingleInstance()) exit(0);

  if (desktop) {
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
  }

  final db = await UsageDb.open();
  final device = await DeviceInfo.load(db);
  final cloud =
      CloudService(db, FirebaseRest(kFirebaseApiKey, kFirebaseProjectId));
  await cloud.init();

  Tracker? tracker;
  if (desktop) {
    tracker = Tracker(db);
    await tracker.start();
  }

  final sync =
      SyncService(db: db, cloud: cloud, device: device, tracker: tracker);
  sync.start();
  final repo = UsageRepository(db: db, cloud: cloud, device: device);

  final savedTheme = await db.getSetting('theme');
  final initialTheme = ThemeMode.values.firstWhere(
    (m) => m.name == savedTheme,
    orElse: () => ThemeMode.system,
  );

  runApp(TimeTrackerApp(
    services: Services(
      db: db,
      cloud: cloud,
      device: device,
      sync: sync,
      repo: repo,
      tracker: tracker,
    ),
    initialThemeMode: initialTheme,
  ));
}

class TimeTrackerApp extends StatefulWidget {
  const TimeTrackerApp({
    super.key,
    required this.services,
    required this.initialThemeMode,
  });

  final Services services;
  final ThemeMode initialThemeMode;

  @override
  State<TimeTrackerApp> createState() => _TimeTrackerAppState();
}

class _TimeTrackerAppState extends State<TimeTrackerApp>
    with WindowListener, TrayListener {
  late ThemeMode _themeMode = widget.initialThemeMode;
  Tracker? get _tracker => widget.services.tracker;

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows) {
      windowManager.addListener(this);
      trayManager.addListener(this);
      _tracker?.paused.addListener(_updateTrayMenu);
      _initTray();
    }
  }

  @override
  void dispose() {
    if (Platform.isWindows) {
      windowManager.removeListener(this);
      trayManager.removeListener(this);
      _tracker?.paused.removeListener(_updateTrayMenu);
    }
    super.dispose();
  }

  // ---- theme -------------------------------------------------------------

  Future<void> _setThemeMode(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    await widget.services.db.setSetting('theme', mode.name);
  }

  ThemeData _buildTheme(Brightness brightness) {
    const seed = Color(0xFF4F46E5);
    final cs = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    return ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      fontFamily: Platform.isWindows ? 'Segoe UI' : null,
      splashFactory: NoSplash.splashFactory,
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

  // ---- tray (Windows) ----------------------------------------------------

  Future<void> _initTray() async {
    await trayManager.setIcon('assets/tray_icon.ico');
    await trayManager.setToolTip('Time Tracker');
    await _updateTrayMenu();
  }

  Future<void> _updateTrayMenu() async {
    final paused = _tracker?.paused.value ?? false;
    await trayManager.setContextMenu(Menu(items: [
      MenuItem(key: 'show', label: 'Open dashboard'),
      MenuItem(
          key: 'toggle', label: paused ? 'Resume tracking' : 'Pause tracking'),
      MenuItem.separator(),
      MenuItem(key: 'quit', label: 'Quit'),
    ]));
  }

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
        final t = _tracker;
        if (t != null) await t.setPaused(!t.paused.value);
        break;
      case 'quit':
        await widget.services.sync.syncNow();
        await _tracker?.dispose();
        await trayManager.destroy();
        await windowManager.destroy();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cloud = widget.services.cloud;
    return MaterialApp(
      title: 'Time Tracker',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      themeAnimationDuration: Duration.zero,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      home: ListenableBuilder(
        listenable: cloud,
        builder: (context, _) {
          if (!cloud.signedIn && !cloud.skipped) {
            return LoginPage(cloud: cloud);
          }
          return Dashboard(
            services: widget.services,
            themeMode: _themeMode,
            onThemeChanged: _setThemeMode,
          );
        },
      ),
    );
  }
}

ServerSocket? _instanceLock; // kept alive for the whole run

/// Returns false when another copy is already running (and asks it to show itself).
Future<bool> _acquireSingleInstance() async {
  const port = 48731;
  try {
    _instanceLock = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
    _instanceLock!.listen((client) async {
      client.destroy();
      await windowManager.show();
      await windowManager.focus();
    });
    return true;
  } on SocketException {
    try {
      final c = await Socket.connect(InternetAddress.loopbackIPv4, port,
          timeout: const Duration(seconds: 1));
      c.destroy();
    } catch (_) {}
    return false;
  }
}
