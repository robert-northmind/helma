import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/themed_page.dart';
import '../../../l10n/app_localizations.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../settings/presentation/settings_view_model.dart';
import '../domain/timer_left.dart';

/// Parent mode → Timer: "you can listen for 20 more minutes". Length and
/// what happens at the end switch in place with left/right; Start starts it
/// and goes to the shelves, for the child to carry on. While one runs,
/// Start again replaces it and Cancel timer ends it.
class TimerScreen extends ConsumerWidget {
  const TimerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(timerViewModelProvider);
    final TimerActions actions = ref.read(timerViewModelProvider.notifier);
    final left = ref.watch(timerLeftProvider);
    final l10n = context.l10n;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.up:
          actions.moveSelection(-1);
        case PadAction.down:
          actions.moveSelection(1);
        case PadAction.left || PadAction.right || PadAction.a
            when state.list.selectedRow.isChoice:
          actions.change(a == PadAction.left ? -1 : 1);
        case PadAction.a:
          switch (state.list.selectedRow.topic) {
            case SettingsTopic.timerStart || SettingsTopic.timerStartAgain:
              actions.start().then((started) {
                if (started && context.mounted) goToLibrary(context);
              });
            case SettingsTopic.timerCancel:
              actions.cancel();
            default:
          }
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
          title: l10n.timer,
          state: state.list,
          value: (row) => switch (row.topic) {
            SettingsTopic.timerLength => RowChoice(
              l10n.minutesShort(state.minutes),
            ),
            SettingsTopic.timerMode => RowChoice(state.mode.label(l10n)),
            SettingsTopic.timerCancel when left != null => RowDetail(
              l10n.timerLeft(shortLength(left, l10n)),
            ),
            _ => const RowOpens(),
          },
        ),
      ),
    );
  }
}

extension TimerModeLabel on TimerMode {
  String label(AppLocalizations l10n) => switch (this) {
    TimerMode.alarm => l10n.timerAlarm,
    TimerMode.lock => l10n.timerLock,
  };
}

class TimerUiState extends Equatable {
  const TimerUiState({
    required this.list,
    this.minutes = 20,
    this.mode = TimerMode.alarm,
  });

  final SettingsUiState list;
  final int minutes;
  final TimerMode mode;

  TimerUiState copyWith({
    SettingsUiState? list,
    int? minutes,
    TimerMode? mode,
  }) => TimerUiState(
    list: list ?? this.list,
    minutes: minutes ?? this.minutes,
    mode: mode ?? this.mode,
  );

  @override
  List<Object?> get props => [list, minutes, mode];
}

abstract interface class TimerActions implements SettingsActions {
  /// Left (-1) or right (+1) on the selected choice row.
  void change(int delta);

  /// Starts the timer; false when the service didn't take it.
  Future<bool> start();

  Future<void> cancel();
}

final timerViewModelProvider =
    NotifierProvider.autoDispose<TimerViewModel, TimerUiState>(
      TimerViewModel.new,
    );

class TimerViewModel extends Notifier<TimerUiState> implements TimerActions {
  /// What Length steps through.
  static const lengths = [5, 10, 15, 20, 30, 45, 60, 90, 120];

  static const _length = SettingsRow(
    Icons.hourglass_bottom_rounded,
    SettingsTopic.timerLength,
  );
  static const _mode = SettingsRow(
    Icons.notifications_active_rounded,
    SettingsTopic.timerMode,
  );

  static List<SettingsRow> _rows({required bool running}) => [
    _length,
    _mode,
    if (!running)
      const SettingsRow(Icons.play_arrow_rounded, SettingsTopic.timerStart)
    else ...[
      const SettingsRow(Icons.replay_rounded, SettingsTopic.timerStartAgain),
      const SettingsRow(Icons.timer_off_rounded, SettingsTopic.timerCancel),
    ],
  ];

  @override
  TimerUiState build() {
    final running =
        ref.watch(listenTimerProvider.select((t) => t.phase)) ==
        TimerPhase.running;
    final previous = stateOrNull;
    final rows = _rows(running: running);
    if (previous != null) {
      // Started or cancelled: same choices, the rows change.
      return previous.copyWith(
        list: SettingsUiState(
          rows: rows,
          selected: previous.list.selected.clamp(0, rows.length - 1),
        ),
      );
    }
    _load();
    return TimerUiState(list: SettingsUiState(rows: rows, selected: 0));
  }

  Future<void> _load() async {
    try {
      final last = await ref.read(playerBackendProvider).lastTimerChoice();
      if (!ref.mounted) return;
      state = state.copyWith(minutes: last.minutes, mode: last.mode);
    } on Object catch (e) {
      debugPrint('timer: $e');
    }
  }

  @override
  void moveSelection(int delta) {
    final list = state.list;
    state = state.copyWith(
      list: SettingsUiState(
        rows: list.rows,
        selected: (list.selected + delta).clamp(0, list.rows.length - 1),
      ),
    );
  }

  @override
  void change(int delta) {
    switch (state.list.selectedRow.topic) {
      case SettingsTopic.timerLength:
        // A length picked last that isn't in the list steps to its
        // neighbour.
        final at = lengths.indexWhere((m) => m >= state.minutes);
        final i = at < 0 ? lengths.length - 1 : at;
        final next =
            lengths[state.minutes == lengths[i] || delta < 0
                ? (i + delta).clamp(0, lengths.length - 1)
                : i];
        state = state.copyWith(minutes: next);
      case SettingsTopic.timerMode:
        state = state.copyWith(
          mode: state.mode == TimerMode.alarm
              ? TimerMode.lock
              : TimerMode.alarm,
        );
      default:
    }
  }

  @override
  Future<bool> start() async {
    try {
      await ref
          .read(playerBackendProvider)
          .startTimer(minutes: state.minutes, mode: state.mode);
      return true;
    } on Object catch (e) {
      debugPrint('timer: not started: $e');
      return false;
    }
  }

  @override
  Future<void> cancel() async {
    try {
      await ref.read(playerBackendProvider).cancelTimer();
    } on Object catch (e) {
      debugPrint('timer: not cancelled: $e');
    }
  }
}
