import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/settings/screen_sleep.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/themed_page.dart';
import '../../../l10n/app_localizations.dart';
import 'settings_view_model.dart';

/// Settings as a list: up/down picks a row; A opens its screen, or for
/// Theme, Language and Screen timeout, left/right (and A) switch in place.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(settingsViewModelProvider);
    final SettingsActions actions = ref.read(
      settingsViewModelProvider.notifier,
    );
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
        child: SettingsList(
          title: l10n.settings,
          state: state,
          value: (row) => switch (row.topic) {
            SettingsTopic.theme => RowChoice(look.label(l10n)),
            SettingsTopic.language => RowChoice(language.name, flag: language),
            SettingsTopic.screenSleep => RowChoice(screenSleep.label(l10n)),
            _ => null,
          },
        ),
      ),
    );
  }
}

/// A screen of [SettingsRow]s under [title], the selected one kept in view
/// near the middle. [value]: a row's own value, else it opens a screen or
/// comes later. [footer]: a line under the rows.
class SettingsList extends StatefulWidget {
  const SettingsList({
    super.key,
    required this.title,
    required this.state,
    this.value,
    this.footer,
  });

  final String title;
  final SettingsUiState state;
  final RowValue? Function(SettingsRow row)? value;
  final String? footer;

  @override
  State<SettingsList> createState() => _SettingsListState();
}

class _SettingsListState extends State<SettingsList> {
  final _scroll = ScrollController();
  final _rows = <int, GlobalKey>{};

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(SettingsList old) {
    super.didUpdateWidget(old);
    if (old.state.selected != widget.state.selected) {
      _reveal(widget.state.selected);
    }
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
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;
    final state = widget.state;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 28, 32, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: style.screenTitle),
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
                        label: row.topic.label(l10n),
                        selected: i == state.selected,
                        value:
                            widget.value?.call(row) ??
                            (row.route == null
                                ? const RowLater()
                                : const RowOpens()),
                      ),
                    ),
                  if (widget.footer case final footer?)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                      child: Text(
                        footer,
                        key: const ValueKey('settings-footer'),
                        style: style.body.copyWith(color: style.dim),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

extension on SettingsTopic {
  String label(AppLocalizations l10n) => switch (this) {
    SettingsTopic.theme => l10n.theme,
    SettingsTopic.language => l10n.language,
    SettingsTopic.screenSleep => l10n.screenTimeout,
    SettingsTopic.parentMode => l10n.parentMode,
    SettingsTopic.deviceInfo => l10n.deviceInfo,
    SettingsTopic.manageLibrary => l10n.manageLibrary,
    SettingsTopic.learning => l10n.learn,
    SettingsTopic.wifi => l10n.wifi,
    SettingsTopic.bluetooth => l10n.bluetooth,
    SettingsTopic.maxVolume => l10n.maxVolume,
    SettingsTopic.timer => l10n.timer,
    SettingsTopic.timeZone => l10n.timeZone,
    SettingsTopic.timerLength => l10n.timerLength,
    SettingsTopic.timerMode => l10n.timerWhenUp,
    SettingsTopic.timerStart => l10n.timerStart,
    SettingsTopic.timerStartAgain => l10n.timerStartAgain,
    SettingsTopic.timerCancel => l10n.timerCancel,
    SettingsTopic.volumeOutput => l10n.volumeInUse,
    SettingsTopic.volumeSpeaker => l10n.speaker,
    SettingsTopic.volumeHeadphones => l10n.headphones,
    SettingsTopic.volumeBluetooth => l10n.bluetooth,
    SettingsTopic.softwareUpdate => l10n.softwareUpdate,
    SettingsTopic.changePin => l10n.changePin,
  };
}
