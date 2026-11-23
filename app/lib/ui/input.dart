import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app.dart';
import '../backend/models.dart';

export '../backend/models.dart' show PadAction;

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
};

/// Delivers [PadAction]s from the keyboard and the device service to the
/// screen on top.
class PadListener extends StatefulWidget {
  const PadListener({super.key, required this.onAction, required this.child});

  /// Returns true if the screen used the action.
  final bool Function(PadAction action) onAction;
  final Widget child;

  @override
  State<PadListener> createState() => _PadListenerState();
}

class _PadListenerState extends State<PadListener> {
  StreamSubscription<PadAction>? _buttons;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _buttons ??= AppScope.of(context).backend.buttons.listen((action) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        widget.onAction(action);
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
    autofocus: true,
    onKeyEvent: (node, event) {
      // The pad has no auto-repeat; ignore the Mac keyboard's.
      if (event is! KeyDownEvent) return KeyEventResult.ignored;
      final action = _keys[event.logicalKey];
      if (action == null) return KeyEventResult.ignored;
      return widget.onAction(action)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    },
    child: widget.child,
  );
}
