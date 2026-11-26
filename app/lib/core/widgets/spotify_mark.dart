import 'package:flutter/widgets.dart';

import '../theme/art/pixel.dart';

const _green = Color(0xff1ed760);
const _black = Color(0xff121212);

/// Spotify's mark, drawn in code: a green disc with three arcs, inside a
/// ring in [ring] that sets it off from the cover under it. Marks a cover
/// that plays from Spotify.
class SpotifyMark extends StatelessWidget {
  const SpotifyMark({super.key, required this.size, required this.ring});

  final double size;
  final Color ring;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _MarkPainter(ring));
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.ring);
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final centre = Offset(s / 2, s / 2);
    canvas
      ..drawCircle(centre, s / 2, Paint()..color = ring)
      ..drawCircle(centre, s * 0.43, Paint()..color = _green);
    // Three arcs, each shorter and thinner than the one above; points and
    // widths as fractions of the size.
    const arcs = [
      (0.25, 0.39, 0.52, 0.25, 0.77, 0.44, 0.085),
      (0.28, 0.53, 0.52, 0.42, 0.73, 0.58, 0.07),
      (0.31, 0.66, 0.51, 0.58, 0.68, 0.70, 0.058),
    ];
    for (final (x0, y0, cx, cy, x1, y1, width) in arcs) {
      canvas.drawPath(
        Path()
          ..moveTo(x0 * s, y0 * s)
          ..quadraticBezierTo(cx * s, cy * s, x1 * s, y1 * s),
        Paint()
          ..color = _black
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = width * s,
      );
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.ring != ring;
}

/// The mark in blocks, for pixel looks: a 13×13 disc with stepped arcs on
/// a one-block [edge] around it. Drawn at whole-pixel blocks, so it is
/// only about [size] wide.
class PixelSpotifyMark extends StatelessWidget {
  const PixelSpotifyMark({super.key, required this.size, required this.edge});

  final double size;
  final Color edge;

  static const _disc = [
    '....#####....',
    '..#########..',
    '.###########.',
    '.###########.',
    '#############',
    '#############',
    '#############',
    '#############',
    '#############',
    '.###########.',
    '.###########.',
    '..#########..',
    '....#####....',
  ];
  static const _arcs = [
    '.............',
    '.............',
    '.............',
    '...#######...',
    '..##.....##..',
    '.............',
    '....#####....',
    '...##...##...',
    '.............',
    '....#####....',
    '....#...#....',
    '.............',
    '.............',
  ];

  @override
  Widget build(BuildContext context) {
    final cell = (size / 15).roundToDouble().clamp(1.0, 8.0);
    return CustomPaint(
      size: Size.square(cell * 15),
      painter: _PixelMarkPainter(cell, edge),
    );
  }
}

class _PixelMarkPainter extends CustomPainter {
  const _PixelMarkPainter(this.cell, this.edge);
  final double cell;
  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    final at = Offset(cell, cell);
    final outline = Paint()..color = edge;
    for (final (dx, dy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
      paintBitmap(
        canvas,
        PixelSpotifyMark._disc,
        outline,
        cell,
        at + Offset(dx * cell, dy * cell),
      );
    }
    paintBitmap(
      canvas,
      PixelSpotifyMark._disc,
      Paint()..color = _green,
      cell,
      at,
    );
    paintBitmap(
      canvas,
      PixelSpotifyMark._arcs,
      Paint()..color = _black,
      cell,
      at,
    );
  }

  @override
  bool shouldRepaint(_PixelMarkPainter old) =>
      old.cell != cell || old.edge != edge;
}
