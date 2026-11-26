import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backend/backend_providers.dart';
import '../router/app_router.dart';
import 'pad_action.dart';

export 'pad_action.dart';

/// Mac keyboard (and the stage 1 uinput bridge, `scripts/pad_to_keys.py`).
final _keys = {
  LogicalKeyboardKey.arrowUp: PadAction.up,
  LogicalKeyboardKey.arrowDown: PadAction.down,
  LogicalKeyboardKey.arrowLeft: PadAction.left,
  LogicalKeyboardKey.arrowRight: PadAction.right,
  LogicalKeyboardKey.enter: PadAction.a,
  LogicalKeyboardKey.escape: PadAction.b,
  LogicalKeyboardKey.home: PadAction.home,
  LogicalKeyboardKey.space: PadAction.start,
  LogicalKeyboardKey.keyX: PadAction.x,
  LogicalKeyboardKey.keyY: PadAction.y,
};

/// Delivers [PadAction]s from the keyboard and the device service to the
/// screen on top. Start (and star) always goes to the home screen; X opens
/// now playing unless the screen uses it. With [takesEveryButton], the
/// screen gets Start and X too (the listening timer's screens).
class PadListener extends ConsumerStatefulWidget {
  const PadListener({
    super.key,
    required this.onAction,
    this.onRelease,
    this.takesEveryButton = false,
    required this.child,
  });

  /// A button went down. Returns true if the screen used it.
  final bool Function(PadAction action) onAction;

  /// A button came up; for screens that tell taps from holds.
  final void Function(PadAction action)? onRelease;
  final bool takesEveryButton;
  final Widget child;

  @override
  ConsumerState<PadListener> createState() => _PadListenerState();
}

class _PadListenerState extends ConsumerState<PadListener> {
  StreamSubscription<PadEvent>? _buttons;

  bool _press(PadAction action) {
    if (widget.takesEveryButton) return widget.onAction(action);
    if (action == PadAction.start) {
      goHome(context);
      return true;
    }
    if (widget.onAction(action)) return true;
    if (action == PadAction.x) {
      openNowPlaying(context);
      return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _buttons = ref.read(playerBackendProvider).buttons.listen((event) {
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
      if (event.pressed) {
        _press(event.action);
      } else {
        widget.onRelease?.call(event.action);
      }
    });
  }

  @override
  void dispose() {
    _buttons?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    // Only the screen on top: a covered screen built anew must not take
    // the keyboard from it.
    autofocus: ModalRoute.isCurrentOf(context) ?? true,
    onKeyEvent: (node, event) {
      // The pad has no auto-repeat; ignore the Mac keyboard's.
      final action = _keys[event.logicalKey];
      if (action == null || event is KeyRepeatEvent) {
        return KeyEventResult.ignored;
      }
      if (event is KeyUpEvent) {
        widget.onRelease?.call(action);
        return KeyEventResult.handled;
      }
      return _press(action) ? KeyEventResult.handled : KeyEventResult.ignored;
    },
    child: widget.child,
  );
}
