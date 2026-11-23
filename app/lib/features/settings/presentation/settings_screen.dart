import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/input/pad_listener.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import 'settings_view_model.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(settingsViewModelProvider);
    final SettingsActions actions = ref.read(
      settingsViewModelProvider.notifier,
    );
    final text = Theme.of(context).textTheme;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.up:
          actions.moveSelection(-1);
        case PadAction.down:
          actions.moveSelection(1);
        case PadAction.b:
          Navigator.of(context).pop();
        case PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    return Scaffold(
      body: PadListener(
        onAction: onAction,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Settings', style: text.headlineMedium),
              const SizedBox(height: 16),
              for (final (i, row) in state.rows.indexed)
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
                      color: i == state.selected
                          ? Palette.accent
                          : Colors.transparent,
                      width: 4,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(row.icon, size: 32, color: Palette.dim),
                      const SizedBox(width: 16),
                      Expanded(child: Text(row.label, style: text.titleLarge)),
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
