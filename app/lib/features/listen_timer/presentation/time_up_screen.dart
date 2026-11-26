import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/button_hint.dart';
import '../../../core/widgets/themed_page.dart';
import '../../parent_mode/domain/parent_lock.dart';
import '../../parent_mode/presentation/pin_pad.dart';
import '../../parent_mode/presentation/pin_view_model.dart';

/// The listening timer ran out. The router keeps this over every screen
/// while it applies (see [ListenTimer.blocks]).
///
/// After an alarm: "Time's up!", and any button closes it. While locked:
/// A asks for the parent PIN, then offers Unlock or more minutes (another
/// timer that locks); every other button does nothing.
class TimeUpScreen extends ConsumerStatefulWidget {
  const TimeUpScreen({super.key});

  /// What the lock screen offers after the PIN, besides Unlock.
  static const moreMinutes = [10, 20];

  @override
  ConsumerState<TimeUpScreen> createState() => _TimeUpScreenState();
}

enum _Step { face, pin, choose }

class _TimeUpScreenState extends ConsumerState<TimeUpScreen> {
  var _step = _Step.face;
  var _selected = 0;

  void _to(_Step step) {
    if (step != _Step.choose) {
      // The PIN opened Parent mode too: close it again.
      ref.read(parentLockProvider.notifier).lock();
    }
    setState(() {
      _step = step;
      _selected = 0;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (e) {
      debugPrint('timer: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final timer = ref.watch(listenTimerProvider);
    final locked = timer.phase == TimerPhase.locked;
    final backend = ref.read(playerBackendProvider);
    // Walked away from it: the PIN is asked for again.
    ref.listen(screenOnProvider, (_, on) {
      if (!on && _step != _Step.face) _to(_Step.face);
    });
    if (!locked && _step != _Step.face) {
      // Unlocked meanwhile (or by this screen): the router moves on.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _to(_Step.face);
      });
    }
    return ThemedPage(
      quiet: true,
      child: switch (_step) {
        _Step.pin => PinPad(
          purpose: PinPurpose.unlock,
          title: context.l10n.unlock,
          onDone: () => _to(_Step.choose),
          onBack: () => _to(_Step.face),
        ),
        _Step.choose => _Choices(
          selected: _selected,
          onAction: (a) {
            final count = TimeUpScreen.moreMinutes.length + 1;
            switch (a) {
              case PadAction.up || PadAction.down:
                setState(() {
                  _selected = (_selected + (a == PadAction.up ? -1 : 1)).clamp(
                    0,
                    count - 1,
                  );
                });
              case PadAction.a when _selected == 0:
                _run(backend.cancelTimer);
                ref.read(parentLockProvider.notifier).lock();
              case PadAction.a:
                final minutes = TimeUpScreen.moreMinutes[_selected - 1];
                _run(
                  () => backend.startTimer(
                    minutes: minutes,
                    mode: TimerMode.lock,
                  ),
                );
                ref.read(parentLockProvider.notifier).lock();
              case PadAction.b:
                _to(_Step.face);
              default:
            }
          },
        ),
        _Step.face => PadListener(
          takesEveryButton: true,
          onAction: (a) {
            if (!locked) {
              _run(backend.dismissTimer);
            } else if (a == PadAction.a) {
              _to(_Step.pin);
            }
            return true;
          },
          child: _Face(locked: locked),
        ),
      },
    );
  }
}

class _Face extends StatelessWidget {
  const _Face({required this.locked});
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 28, 32, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  locked ? Icons.lock_clock_rounded : Icons.bedtime_rounded,
                  size: 112,
                  color: style.accent,
                ),
                const SizedBox(height: 20),
                Text(
                  l10n.timeUp,
                  key: const ValueKey('time-up'),
                  style: style.screenTitle.copyWith(fontSize: 48),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  locked ? l10n.timeUpLocked : l10n.timeUpPress,
                  style: style.title.copyWith(color: style.dim),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          SizedBox(
            height: 32,
            child: locked
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [ButtonHint(button: 'A', label: l10n.unlock)],
                  )
                : null,
          ),
        ],
      ),
    );
  }
}

/// After the PIN: Unlock, or a few more minutes.
class _Choices extends StatelessWidget {
  const _Choices({required this.selected, required this.onAction});
  final int selected;
  final void Function(PadAction) onAction;

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;
    final rows = [
      (Icons.lock_open_rounded, l10n.unlock),
      for (final m in TimeUpScreen.moreMinutes)
        (Icons.more_time_rounded, l10n.moreMinutes(m)),
    ];
    return PadListener(
      takesEveryButton: true,
      onAction: (a) {
        onAction(a);
        return true;
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 28, 32, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.unlock, style: style.screenTitle),
            const SizedBox(height: 12),
            for (final (i, (icon, label)) in rows.indexed)
              style.listRow(
                icon: icon,
                label: label,
                selected: i == selected,
                value: const RowOpens(),
              ),
            const Spacer(),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ButtonHint(button: 'A', label: l10n.ok),
                const SizedBox(width: 24),
                ButtonHint(button: 'B', label: l10n.back),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
