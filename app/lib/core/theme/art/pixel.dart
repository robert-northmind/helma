import 'package:flutter/widgets.dart';

/// Pixel bitmaps: rows of '#' (or '1') and '.', drawn as [cell]-sized
/// squares. Draw them at whole-pixel cells, so they stay crisp.
abstract final class Bitmaps {
  static const letters = {
    'H': ['10001', '10001', '10001', '11111', '10001', '10001', '10001'],
    'E': ['11111', '10000', '10000', '11110', '10000', '10000', '11111'],
    'L': ['10000', '10000', '10000', '10000', '10000', '10000', '11111'],
    'M': [
      '1000001',
      '1100011',
      '1010101',
      '1001001',
      '1000001',
      '1000001',
      '1000001',
    ],
    'A': ['01110', '10001', '10001', '11111', '10001', '10001', '10001'],
  };
  // The status bar's Bluetooth mark: the rune and headphones.
  static const bluetooth = [
    '..#..',
    '..##.',
    '#.#.#',
    '.###.',
    '..#..',
    '.###.',
    '#.#.#',
    '..##.',
    '..#..',
  ];
  static const headphones = [
    '..#####..',
    '.#.....#.',
    '#.......#',
    '#.......#',
    '###...###',
    '###...###',
    '###...###',
    '.##...##.',
  ];
  // Book, note and cog: 24×24, from HackerNoon's Pixel Icon Library
  // (book-heart-solid, music-solid, cog-solid; CC BY 4.0, see
  // assets/icons/CREDITS.md).
  static const book = [
    '........................',
    '....#################...',
    '...###################..',
    '..####################..',
    '..####################..',
    '..######...###...#####..',
    '..#####.....#.....####..',
    '..#####...........####..',
    '..#####...........####..',
    '..######.........#####..',
    '..#######.......######..',
    '..########.....#######..',
    '..#########...########..',
    '..##########.#########..',
    '..####################..',
    '..####################..',
    '..###################...',
    '..####............##....',
    '..###.............##....',
    '..###.............##....',
    '..####............###...',
    '...###################..',
    '....#################...',
    '........................',
  ];
  static const note = [
    '........................',
    '.....................##.',
    '..................#####.',
    '...............########.',
    '...........############.',
    '........###############.',
    '......#################.',
    '......#################.',
    '......############..###.',
    '......#########.....###.',
    '......#####.........###.',
    '......###...........###.',
    '......###...........###.',
    '......###........######.',
    '......###.......#######.',
    '......###......########.',
    '...######......########.',
    '..#######......########.',
    '.########.......######..',
    '.########........####...',
    '.########...............',
    '..######................',
    '...####.................',
    '........................',
  ];
  static const gear = [
    '........................',
    '..........####..........',
    '..........####..........',
    '.....##..######..##.....',
    '....################....',
    '...##################...',
    '...##################...',
    '....################....',
    '....################....',
    '...#######....#######...',
    '.########......########.',
    '.########......########.',
    '.########......########.',
    '.########......########.',
    '...#######....#######...',
    '....################....',
    '....################....',
    '...##################...',
    '...##################...',
    '....################....',
    '.....##..######..##.....',
    '..........####..........',
    '..........####..........',
    '........................',
  ];
  // Drawn for this app: an A block, a 1 block and a clock.
  static const learn = [
    '........................',
    '.##########..##########.',
    '.##########..##########.',
    '.####..####..####..####.',
    '.###.##.###..###...####.',
    '.###.##.###..####..####.',
    '.###....###..####..####.',
    '.###.##.###..####..####.',
    '.###.##.###..###....###.',
    '.##########..##########.',
    '.##########..##########.',
    '........................',
    '.........#####..........',
    '........#######.........',
    '.......####.####........',
    '......#####.#####.......',
    '......#####.#####.......',
    '......#####...###.......',
    '......###########.......',
    '......###########.......',
    '.......#########........',
    '........#######.........',
    '.........#####..........',
    '........................',
  ];
  static const down = ['#######', '.#####.', '..###..', '...#...'];
  static const play = [
    '#.......',
    '###.....',
    '#####...',
    '#######.',
    '#######.',
    '#####...',
    '###.....',
    '#.......',
  ];
  static const pause = [
    '###..###',
    '###..###',
    '###..###',
    '###..###',
    '###..###',
    '###..###',
    '###..###',
    '###..###',
  ];
}

/// A bitmap from [Bitmaps], crisp at any [cell] size.
class PixelArt extends StatelessWidget {
  const PixelArt(this.rows, {super.key, required this.color, this.cell = 4});

  final List<String> rows;
  final Color color;
  final double cell;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(rows.first.length * cell, rows.length * cell),
    painter: _PixelPainter(rows, color, cell),
  );
}

class _PixelPainter extends CustomPainter {
  _PixelPainter(this.rows, this.color, this.cell);
  final List<String> rows;
  final Color color;
  final double cell;

  @override
  void paint(Canvas canvas, Size size) =>
      paintBitmap(canvas, rows, Paint()..color = color, cell);

  @override
  bool shouldRepaint(_PixelPainter old) =>
      old.rows != rows || old.color != color || old.cell != cell;
}

/// Paints [rows] at [origin], merging runs in a row into one rectangle.
void paintBitmap(
  Canvas canvas,
  List<String> rows,
  Paint paint,
  double cell, [
  Offset origin = Offset.zero,
]) {
  for (var y = 0; y < rows.length; y++) {
    final row = rows[y];
    var x = 0;
    while (x < row.length) {
      if (row[x] == '#' || row[x] == '1') {
        final start = x;
        while (x < row.length && (row[x] == '#' || row[x] == '1')) {
          x++;
        }
        canvas.drawRect(
          Rect.fromLTWH(
            origin.dx + start * cell,
            origin.dy + y * cell,
            (x - start) * cell,
            cell,
          ),
          paint,
        );
      } else {
        x++;
      }
    }
  }
}

/// A word in the 5×7 pixel letters of [Bitmaps.letters], with a one-cell
/// drop shadow in [shadow].
class PixelWord extends StatelessWidget {
  const PixelWord(
    this.word, {
    super.key,
    required this.color,
    required this.shadow,
    this.cell = 8,
  });

  final String word;
  final Color color, shadow;
  final double cell;

  int get _width {
    var w = 0;
    for (final ch in word.split('')) {
      w += Bitmaps.letters[ch]!.first.length + 1;
    }
    return w; // the last gap holds the shadow
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(_width * cell, 8 * cell),
    painter: _WordPainter(word, color, shadow, cell),
  );
}

class _WordPainter extends CustomPainter {
  _WordPainter(this.word, this.color, this.shadow, this.cell);
  final String word;
  final Color color, shadow;
  final double cell;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (paint, dy) in [
      (Paint()..color = shadow, cell),
      (Paint()..color = color, 0.0),
    ]) {
      var x = 0.0;
      for (final ch in word.split('')) {
        final g = Bitmaps.letters[ch]!;
        paintBitmap(canvas, g, paint, cell, Offset(x, dy));
        x += (g.first.length + 1) * cell;
      }
    }
  }

  @override
  bool shouldRepaint(_WordPainter old) =>
      old.word != word || old.color != color || old.cell != cell;
}

/// A box with chunky pixel edges: [color] fills the child's rectangle and
/// sticks out [edge] on each side, leaving the corners notched.
class PixelBox extends StatelessWidget {
  const PixelBox({
    super.key,
    required this.color,
    this.edge = 6,
    this.fill = true,
    required this.child,
  });

  final Color color;
  final double edge;

  /// False: only the frame around the child.
  final bool fill;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _PixelBoxPainter(color, edge, fill), child: child);
}

class _PixelBoxPainter extends CustomPainter {
  _PixelBoxPainter(this.color, this.edge, this.fill);
  final Color color;
  final double edge;
  final bool fill;

  @override
  void paint(Canvas canvas, Size size) {
    if (color.a == 0) return;
    final p = Paint()..color = color;
    final w = size.width, h = size.height, e = edge;
    if (fill) canvas.drawRect(Offset.zero & size, p);
    canvas
      ..drawRect(Rect.fromLTWH(0, -e, w, e), p)
      ..drawRect(Rect.fromLTWH(0, h, w, e), p)
      ..drawRect(Rect.fromLTWH(-e, 0, e, h), p)
      ..drawRect(Rect.fromLTWH(w, 0, e, h), p);
  }

  @override
  bool shouldRepaint(_PixelBoxPainter old) =>
      old.color != color || old.edge != edge || old.fill != fill;
}
