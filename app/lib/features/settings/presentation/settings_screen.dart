import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/input/pad_listener.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/themed_page.dart';
import 'settings_view_model.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(settingsViewModelProvider);
    final SettingsActions actions = ref.read(
      settingsViewModelProvider.notifier,
    );
    final style = HelmaStyle.of(context);
    final look = ref.watch(currentLookProvider);
    final LookNotifier looks = ref.read(lookProvider.notifier);

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.up:
          actions.moveSelection(-1);
        case PadAction.down:
          actions.moveSelection(1);
        case PadAction.left when state.selectedRow.isTheme:
          looks.cycle(-1);
        case PadAction.right || PadAction.a when state.selectedRow.isTheme:
          looks.cycle(1);
        case PadAction.a when state.selectedRow.route != null:
          context.go(state.selectedRow.route!);
        case PadAction.b:
          goBack(context);
        case PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    return ThemedPage(
      quiet: true,
      child: PadListener(
        onAction: onAction,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Settings', style: style.screenTitle),
              const SizedBox(height: 12),
              for (final (i, row) in state.rows.indexed)
                style.listRow(
                  icon: row.icon,
                  label: row.label,
                  selected: i == state.selected,
                  value: row.isTheme
                      ? RowChoice(look.label)
                      : row.route == null
                      ? const RowLater()
                      : const RowOpens(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
