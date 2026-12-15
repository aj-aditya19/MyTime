import 'package:flutter/material.dart';
import 'package:launch_at_startup/launch_at_startup.dart';

import '../services/tracker.dart';

class SettingsDialog extends StatefulWidget {
  const SettingsDialog({super.key, required this.tracker});
  final Tracker tracker;

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  bool _startup = false;
  late double _idleMinutes;

  @override
  void initState() {
    super.initState();
    _idleMinutes =
        (widget.tracker.idleLimitSeconds / 60).clamp(1, 15).toDouble();
    launchAtStartup.isEnabled().then((v) {
      if (mounted) setState(() => _startup = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Settings'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Start with Windows'),
              subtitle: const Text('Runs in the system tray in the background'),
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
            const SizedBox(height: 12),
            Text(
                'Stop counting after ${_idleMinutes.round()} min without keyboard/mouse'),
            Slider(
              min: 1,
              max: 15,
              divisions: 14,
              value: _idleMinutes,
              label: '${_idleMinutes.round()} min',
              onChanged: (v) => setState(() => _idleMinutes = v),
              onChangeEnd: (v) => widget.tracker.setIdleLimit(v.round() * 60),
            ),
          ],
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
