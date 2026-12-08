import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/button_hint.dart';
import 'pin_view_model.dart';

/// Four digits under a [title]: up/down change the selected one, left/right
/// and A move along, A on the last one tries the PIN, B steps back a digit
/// and from the first one goes back. Only the
/// selected digit shows; the others are dots, for eyes over the shoulder.
/// [onDone] once the PIN opened Parent mode, or was changed. [onBack]: B
/// does that instead of going back, and Home, Start and X do nothing (the
/// lock screen).
class PinPad extends ConsumerWidget {
  const PinPad({
    super.key,
    required this.purpose,
    required this.title,
    required this.onDone,
    this.onBack,
  });

  final PinPurpose purpose;

  /// The screen's title, e.g. "Parent mode".
  final String title;
  final VoidCallback onDone;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = pinViewModelProvider(purpose);
    final state = ref.watch(provider);
    final PinActions actions = ref.read(provider.notifier);
    ref.listen(provider.select((s) => s.step), (_, step) {
      if (step == PinStep.done) onDone();
    });
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.up:
          actions.changeDigit(1);
        case PadAction.down:
          actions.changeDigit(-1);
        case PadAction.left:
          actions.moveCursor(-1);
        case PadAction.right:
          actions.moveCursor(1);
        case PadAction.a:
          actions.confirm();
        case PadAction.b when actions.stepBack():
          break; // to the digit before
        case PadAction.b when onBack != null:
          onBack!();
        case PadAction.b:
          goBack(context);
        case _ when onBack != null:
          break; // nowhere else to go
        case PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    final ask = switch (state.step) {
      PinStep.enter => l10n.enterParentPin,
      PinStep.choose when purpose == PinPurpose.change => l10n.newParentPin,
      PinStep.choose => l10n.chooseParentPin,
      PinStep.repeat => l10n.repeatPin,
      PinStep.loading || PinStep.done => '',
    };
    final String? message = state.wait > 0
        ? l10n.pinWait(state.wait)
        : switch (state.message) {
            PinMessage.none =>
              state.step == PinStep.choose && state.firstPin
                  ? l10n.chooseParentPinNote
                  : null,
            PinMessage.wrong => l10n.wrongPin,
            PinMessage.mismatch => l10n.pinsDontMatch,
            PinMessage.failed => l10n.somethingWentWrong,
          };
    final warn = state.wait > 0 || state.message != PinMessage.none;
    final showDigits =
        state.step != PinStep.loading && state.step != PinStep.done;

    return PadListener(
      takesEveryButton: onBack != null,
      onAction: onAction,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 28, 32, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: style.screenTitle),
            Expanded(
              child: !showDigits
                  ? const SizedBox()
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          ask,
                          style: style.title,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        Opacity(
                          opacity: state.wait > 0 || state.busy ? 0.4 : 1,
                          child: _Digits(state: state),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 56,
                          child: message == null
                              ? null
                              : Text(
                                  message,
                                  key: const ValueKey('pin-message'),
                                  style: style.body.copyWith(
                                    color: warn ? style.accent : style.dim,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                ),
                        ),
                      ],
                    ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ButtonHint(
                  button: 'A',
                  label: state.cursor < 3 ? l10n.next : l10n.ok,
                ),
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

class _Digits extends StatelessWidget {
  const _Digits({required this.state});
  final PinUiState state;

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    final digit = style.figures.copyWith(fontSize: 48);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, d) in state.digits.indexed) ...[
          if (i > 0) const SizedBox(width: 16),
          _Box(
            selected: i == state.cursor,
            child: i == state.cursor
                ? Text('$d', style: digit.copyWith(color: style.text))
                : Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: style.dim,
                      shape: BoxShape.circle,
                    ),
                  ),
          ),
        ],
      ],
    );
  }
}

/// A digit's box, with up/down arrows on the selected one.
class _Box extends StatelessWidget {
  const _Box({required this.selected, required this.child});
  final bool selected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    final arrow = selected ? style.accent : Colors.transparent;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.keyboard_arrow_up_rounded, size: 32, color: arrow),
        Container(
          width: 72,
          height: 88,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? style.accent : style.dim,
              width: selected ? 4 : 2,
            ),
          ),
          child: child,
        ),
        Icon(Icons.keyboard_arrow_down_rounded, size: 32, color: arrow),
      ],
    );
  }
}
