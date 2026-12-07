import 'package:flutter/widgets.dart';

import '../../../core/theme/art/pulse.dart';

/// A wall of blocks going up while an update installs: as many are laid as
/// [progress] says, and the next one hops above its place until it is. With
/// no [progress] (the updater doesn't say) the wall builds over and over.
/// A few frames a second ([Pulse]), plain rectangles: cheap on the Pi.
class UpdateArt extends StatelessWidget {
  const UpdateArt({
    super.key,
    required this.progress,
    required this.color,
    required this.accent,
    this.radius = 4,
  });

  /// 0..1; null: not known.
  final double? progress;

  /// The blocks, and every third one.
  final Color color, accent;

  /// The blocks' corners; 0 for a look made of pixels.
  final double radius;

  static const columns = 7, rows = 3;
  static const blocks = columns * rows;
  static const size = Size(238, 112);

  @override
  Widget build(BuildContext context) => Pulse(
    every: const Duration(milliseconds: 350),
    builder: (_, frame) {
      final progress = this.progress;
      final laid = progress == null
          ? frame % (blocks + 1)
          : (progress.clamp(0.0, 1.0) * blocks).floor();
      return CustomPaint(
        size: size,
        painter: _Wall(
          laid: laid,
          hop: frame.isOdd,
          color: color,
          accent: accent,
          radius: radius,
        ),
      );
    },
  );
}

class _Wall extends CustomPainter {
  const _Wall({
    required this.laid,
    required this.hop,
    required this.color,
    required this.accent,
    required this.radius,
  });

  final int laid;
  final bool hop;
  final Color color, accent;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 4.0;
    // The top row is where the next block hops.
    final w = (size.width - gap * (UpdateArt.columns - 1)) / UpdateArt.columns;
    final h = (size.height - gap * UpdateArt.rows) / (UpdateArt.rows + 1);
    final paint = Paint();
    void block(int i, {double lift = 0, double alpha = 1}) {
      final row = i ~/ UpdateArt.columns, column = i % UpdateArt.columns;
      // Bottom row first; every other row runs the other way, like a
      // bricklayer walking back.
      final x = row.isEven ? column : UpdateArt.columns - 1 - column;
      final top = size.height - (row + 1) * h - row * gap - lift;
      paint.color = (i % 3 == 2 ? accent : color).withValues(alpha: alpha);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x * (w + gap), top, w, h),
          Radius.circular(radius),
        ),
        paint,
      );
    }

    for (var i = 0; i < UpdateArt.blocks; i++) {
      if (i < laid) {
        block(i);
      } else if (i == laid) {
        block(i, lift: hop ? h * 0.7 : h * 0.25);
      } else {
        block(i, alpha: 0.12); // where the rest will go
      }
    }
  }

  @override
  bool shouldRepaint(_Wall old) =>
      old.laid != laid ||
      old.hop != hop ||
      old.color != color ||
      old.accent != accent ||
      old.radius != radius;
}
