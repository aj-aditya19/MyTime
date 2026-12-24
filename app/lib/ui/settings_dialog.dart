import 'dart:io';

import 'package:flutter/material.dart';
import 'package:launch_at_startup/launch_at_startup.dart';

import '../config.dart';
import '../models/usage_data.dart';
import '../services/android_usage.dart';
import '../services/services.dart';
import 'widgets.dart';

class SettingsDialog extends StatefulWidget {
  const SettingsDialog({super.key, required this.services});
  final Services services;

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  bool _startup = false;
  bool _fullscreen = true;
  double _idleMinutes = 2;
  late final TextEditingController _name;
  List<DeviceRef>? _devices;
  String? _confirm;
  String? _error;

  Services get s => widget.services;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: s.device.name);
    final t = s.tracker;
    if (t != null) {
      _fullscreen = t.keepGamesActive;
      _idleMinutes = (t.idleLimitSeconds / 60).clamp(1, 15).toDouble();
      launchAtStartup.isEnabled().then((v) {
        if (mounted) setState(() => _startup = v);
      });
    }
    _loadDevices();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _loadDevices() async {
    if (!s.cloud.signedIn) return;
    try {
      final d = await s.repo.load(30, refreshRemote: true);
      if (mounted) setState(() => _devices = d.devices);
    } catch (_) {
      if (mounted) setState(() => _devices = const []);
    }
  }

  Widget _deviceRow(DeviceRef d) {
    final cs = Theme.of(context).colorScheme;
    final mine = d.id == s.device.id;
    final sameKind = !mine && d.type == s.device.type;
    final sameName = sameKind && d.name == s.device.name;

    Future<void> run(Future<void> Function() f) async {
      String? err;
      try {
        await f();
        s.repo.clearCache();
      } catch (e) {
        err = '$e';
      }
      if (!mounted) return;
      setState(() {
        _confirm = null;
        _error = err;
      });
      await _loadDevices();
    }

    Widget trailing = const SizedBox.shrink();
    if (!mine) {
      if (_confirm == 'merge:${d.id}') {
        trailing = TextButton(
          onPressed: () => run(() async {
            await s.cloud.moveDevice(d.id, s.device);
            await s.sync.syncNow(full: true);
          }),
          child: const Text('Merge?'),
        );
      } else if (_confirm == 'delete:${d.id}') {
        trailing = TextButton(
          onPressed: () => run(() => s.cloud.deleteDevice(d.id)),
          child: Text('Delete?', style: TextStyle(color: cs.error)),
        );
      } else {
        trailing = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (sameKind)
              IconButton(
                tooltip: 'Merge into this device',
                icon: const Icon(Icons.merge_rounded),
                onPressed: () => setState(() => _confirm = 'merge:${d.id}'),
              ),
            IconButton(
              tooltip: 'Delete this device and its history',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => setState(() => _confirm = 'delete:${d.id}'),
            ),
          ],
        );
      }
    }

    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(deviceIcon(d.type), size: 20),
      title: Text(mine ? '${d.name} (this device)' : d.name),
      subtitle: sameName
          ? const Text(
              'Same name as this device - probably an old copy. Tap merge.')
          : null,
      trailing: trailing,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cloud = s.cloud;
    final tracker = s.tracker;

    return AlertDialog(
      title: const Text('Settings'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Account',
                  style: TextStyle(
                      color: cs.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13)),
              const SizedBox(height: 6),
              if (cloud.signedIn) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.account_circle_rounded),
                  title: Text(cloud.email ?? ''),
                  subtitle: ValueListenableBuilder<String>(
                    valueListenable: s.sync.status,
                    builder: (_, st, __) => Text(st),
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      Navigator.pop(context);
                      await cloud.signOut();
                    },
                    child: const Text('Sign out'),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => s.sync.syncNow(full: true),
                    icon: const Icon(Icons.sync_rounded),
                    label: const Text('Sync everything now'),
                  ),
                ),
              ] else
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.cloud_off_rounded),
                  title: const Text('Not signed in'),
                  subtitle: Text(cloud.configured
                      ? 'Sign in to sync PC, phone and Chrome'
                      : (firebaseConfigProblem ??
                          'Add your Firebase keys in lib/config.dart first')),
                  trailing: FilledButton(
                    onPressed: cloud.configured
                        ? () {
                            Navigator.pop(context);
                            cloud.requireLogin();
                          }
                        : null,
                    child: const Text('Sign in'),
                  ),
                ),
              if (cloud.signedIn) ...[
                const SizedBox(height: 14),
                Text('Devices on your account',
                    style: TextStyle(
                        color: cs.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13)),
                if (_devices == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('Loading...'),
                  )
                else if (_devices!.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('No devices with data in the last 30 days.'),
                  )
                else
                  for (final d in _devices!) _deviceRow(d),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(_error!,
                        style: TextStyle(color: cs.error, fontSize: 12)),
                  ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'This device name',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                // onSubmitted: (_) => _saveName(),
                // onEditingComplete: _saveName,
              ),
              const SizedBox(height: 18),
              if (tracker != null) ...[
                Text('Tracking',
                    style: TextStyle(
                        color: cs.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13)),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Start with Windows'),
                  subtitle:
                      const Text('Runs in the system tray in the background'),
                  value: _startup,
                  onChanged: (v) async {
                    if (v) {
                      await launchAtStartup.enable();
                    } else {
                      await launchAtStartup.disable();
                    }
                    setState(() => _startup = v);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Keep counting games while idle'),
                  subtitle: const Text(
                      'Fullscreen apps marked Gaming count without keyboard/mouse (gamepad, cutscenes). Everything else stops when you are idle.'),
                  value: _fullscreen,
                  onChanged: (v) async {
                    await tracker.setKeepGamesActive(v);
                    setState(() => _fullscreen = v);
                  },
                ),
                const SizedBox(height: 8),
                Text(
                    'Stop counting after ${_idleMinutes.round()} min without keyboard/mouse'),
                Slider(
                  min: 1,
                  max: 15,
                  divisions: 14,
                  value: _idleMinutes,
                  label: '${_idleMinutes.round()} min',
                  onChanged: (v) => setState(() => _idleMinutes = v),
                  onChangeEnd: (v) => tracker.setIdleLimit(v.round() * 60),
                ),
              ],
              if (Platform.isAndroid) ...[
                Text('Phone',
                    style: TextStyle(
                        color: cs.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13)),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.lock_open_rounded),
                  title: const Text('Usage access'),
                  subtitle: const Text('Required to read your screen time'),
                  onTap: AndroidUsage.openSettings,
                ),
              ],
              const SizedBox(height: 14),
              Text(
                'Build: sync-5  ·  keys set: ${cloud.configured}  ·  signed in: ${cloud.signedIn}  ·  offline mode: ${cloud.skipped}',
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
