import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Semantic button actions. Screens handle these, never raw keys, so the
/// source can later change (uinput keys or service messages) in one place.
enum PadAction { up, down, left, right, a, b, home, start }

/// Mac keyboard and the uinput bridge (`scripts/pad_to_keys.py`).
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

/// Focus wrapper that turns key presses into [PadAction]s for one screen.
class PadListener extends StatelessWidget {
  const PadListener({super.key, required this.onAction, required this.child});

  /// Returns true if the screen used the action.
  final bool Function(PadAction action) onAction;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: (node, event) {
      // The pad has no auto-repeat; ignore the Mac keyboard's.
      if (event is! KeyDownEvent) return KeyEventResult.ignored;
      final action = _keys[event.logicalKey];
      if (action == null) return KeyEventResult.ignored;
      return onAction(action) ? KeyEventResult.handled : KeyEventResult.ignored;
    },
    child: child,
  );
}
