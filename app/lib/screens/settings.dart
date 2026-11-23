import 'package:flutter/material.dart';

import '../app.dart';
import '../ui/input.dart';
import '../ui/theme.dart';

/// Placeholder until stage 4 (Wi-Fi, Bluetooth, updates, parent mode).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _rows = [
    (Icons.wifi_rounded, 'Wi-Fi'),
    (Icons.bluetooth_rounded, 'Bluetooth'),
    (Icons.system_update_rounded, 'Software update'),
    (Icons.lock_rounded, 'Parent mode'),
  ];
  int _selected = 0;

  bool _onAction(PadAction a) {
    switch (a) {
      case PadAction.up:
        setState(() => _selected = (_selected - 1).clamp(0, _rows.length - 1));
      case PadAction.down:
        setState(() => _selected = (_selected + 1).clamp(0, _rows.length - 1));
      case PadAction.b:
        Navigator.of(context).pop();
      case PadAction.home:
        goToLibrary(context);
      default:
        return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: PadListener(
        onAction: _onAction,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Settings', style: text.headlineMedium),
              const SizedBox(height: 16),
              for (final (i, (icon, label)) in _rows.indexed)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: Palette.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: i == _selected
                          ? Palette.accent
                          : Colors.transparent,
                      width: 4,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(icon, size: 32, color: Palette.dim),
                      const SizedBox(width: 16),
                      Expanded(child: Text(label, style: text.titleLarge)),
                      Text('Later', style: text.bodyMedium),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
