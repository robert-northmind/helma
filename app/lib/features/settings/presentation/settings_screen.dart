import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/settings/screen_sleep.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/themed_page.dart';
import 'settings_view_model.dart';

/// Settings as a list: up/down picks a row; A opens its screen, or for
/// Theme, Language and Screen timeout, left/right (and A) switch in place. The list scrolls
/// to keep the selected row in view.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _scroll = ScrollController();
  final _rows = <int, GlobalKey>{};

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Keeps the selected row in view, near the middle where it can be.
  void _reveal(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _rows[index]?.currentContext;
      if (row == null || !mounted) return;
      Scrollable.ensureVisible(
        row,
        alignment: 0.5,
        duration: const Duration(milliseconds: 120),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(settingsViewModelProvider);
    ref.listen(
      settingsViewModelProvider.select((s) => s.selected),
      (_, i) => _reveal(i),
    );
    final SettingsActions actions = ref.read(
      settingsViewModelProvider.notifier,
    );
    final style = HelmaStyle.of(context);
    final look = ref.watch(currentLookProvider);
    final LookNotifier looks = ref.read(lookProvider.notifier);
    final language = ref.watch(currentLanguageProvider);
    final LanguageNotifier languages = ref.read(languageProvider.notifier);
    final screenSleep =
        ref.watch(screenSleepProvider).value ?? ScreenSleep.fallback;
    final ScreenSleepNotifier screenSleeps = ref.read(
      screenSleepProvider.notifier,
    );
    final l10n = context.l10n;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.up:
          actions.moveSelection(-1);
        case PadAction.down:
          actions.moveSelection(1);
        case PadAction.left || PadAction.right || PadAction.a
            when state.selectedRow.isChoice:
          final delta = a == PadAction.left ? -1 : 1;
          switch (state.selectedRow.topic) {
            case SettingsTopic.theme:
              looks.cycle(delta);
            case SettingsTopic.language:
              languages.cycle(delta);
            case SettingsTopic.screenSleep:
              screenSleeps.cycle(delta);
            default:
          }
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
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.settings, style: style.screenTitle),
              const SizedBox(height: 12),
              Expanded(
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, row) in state.rows.indexed)
                        KeyedSubtree(
                          key: _rows.putIfAbsent(i, GlobalKey.new),
                          child: style.listRow(
                            icon: row.icon,
                            label: switch (row.topic) {
                              SettingsTopic.manageLibrary => l10n.manageLibrary,
                              SettingsTopic.theme => l10n.theme,
                              SettingsTopic.language => l10n.language,
                              SettingsTopic.screenSleep => l10n.screenTimeout,
                              SettingsTopic.deviceInfo => l10n.deviceInfo,
                              SettingsTopic.wifi => l10n.wifi,
                              SettingsTopic.bluetooth => l10n.bluetooth,
                              SettingsTopic.softwareUpdate =>
                                l10n.softwareUpdate,
                              SettingsTopic.parentMode => l10n.parentMode,
                            },
                            selected: i == state.selected,
                            value: switch (row.topic) {
                              SettingsTopic.theme => RowChoice(
                                look.label(l10n),
                              ),
                              SettingsTopic.language => RowChoice(
                                language.name,
                                flag: language,
                              ),
                              SettingsTopic.screenSleep => RowChoice(
                                screenSleep.label(l10n),
                              ),
                              _ when row.route == null => const RowLater(),
                              _ => const RowOpens(),
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
