import 'dart:async';

import 'pad_action.dart';

/// Held direction buttons keep stepping: [step] runs on the press, again
/// after [after], then every [every] until the release (or [cancel]).
/// [stillMine] stops the repeat once another screen has opened on top,
/// which gets the release instead.
class HoldRepeat {
  HoldRepeat({
    required this.stillMine,
    this.after = const Duration(milliseconds: 350),
    this.every = const Duration(milliseconds: 150),
  });

  final bool Function() stillMine;
  final Duration after, every;

  Timer? _timer;
  PadAction? _held;

  void press(PadAction action, void Function() step) {
    step();
    _timer?.cancel();
    _held = action;
    _timer = Timer(after, () {
      _timer = Timer.periodic(every, (t) {
        if (stillMine()) {
          step();
        } else {
          t.cancel();
        }
      });
    });
  }

  void release(PadAction action) {
    if (action != _held) return;
    cancel();
  }

  void cancel() {
    _timer?.cancel();
    _held = null;
  }
}
