import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A screen in the current look: its backdrop behind [child] and its
/// overlay (if any) on top. Each screen draws its own, so screens that
/// slide over each other stay opaque.
class ThemedPage extends StatelessWidget {
  const ThemedPage({super.key, this.quiet = false, required this.child});
  final Widget child;

  /// A screen of text (or a QR code): the look leaves out its scenery and
  /// overlay.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    final over = quiet ? null : style.foreground();
    return Scaffold(
      // The backdrop paints the background.
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        // Keyed: looks differ in which layers they have, and an unkeyed
        // screen would then be built anew, losing its state and, through
        // its autofocus, taking the keyboard from the screen on top.
        children: [
          KeyedSubtree(
            key: const ValueKey('backdrop'),
            child: style.backdrop(quiet: quiet),
          ),
          KeyedSubtree(key: const ValueKey('screen'), child: child),
          if (over != null)
            KeyedSubtree(key: const ValueKey('overlay'), child: over),
        ],
      ),
    );
  }
}
