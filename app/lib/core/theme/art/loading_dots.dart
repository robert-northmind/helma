import 'package:flutter/widgets.dart';

import 'pulse.dart';

/// Three dots lighting up in turn: something was asked for and is on its
/// way (a Spotify item between play and the first sound). A few frames a
/// second, like the other [Pulse] animations.
class LoadingDots extends StatelessWidget {
  const LoadingDots({
    super.key,
    required this.color,
    this.size = 12,
    this.square = false,
  });

  final Color color;

  /// One dot's width; they sit half of it apart.
  final double size;

  /// Square dots, for the pixel look.
  final bool square;

  @override
  Widget build(BuildContext context) => Pulse(
    every: const Duration(milliseconds: 280),
    builder: (_, frame) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Container(
            width: size,
            height: size,
            margin: EdgeInsets.only(left: i == 0 ? 0 : size / 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: i == frame % 3 ? 1 : 0.3),
              shape: square ? BoxShape.rectangle : BoxShape.circle,
            ),
          ),
      ],
    ),
  );
}
