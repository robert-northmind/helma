import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../l10n/language.dart';

/// A [language]'s flag, drawn (the device has no emoji font): the Union
/// Jack for English, Sweden's and Germany's. 3:2, the Union Jack squeezed
/// to match. With [pixel], drawn in square blocks of that many pixels, for
/// the 8-bit look.
class Flag extends StatelessWidget {
  const Flag(
    this.language, {
    super.key,
    this.width = 36,
    this.pixel,
    this.radius = 3,
    this.border,
  });

  final Language language;
  final double width;
  final double? pixel;
  final double radius;

  /// A frame around it, or none.
  final BorderSide? border;

  double get height => width * 2 / 3;

  @override
  Widget build(BuildContext context) {
    final paint = CustomPaint(
      size: Size(width, height),
      painter: _FlagPainter(language, pixel),
    );
    final b = border;
    return Semantics(
      label: language.name,
      child: Container(
        decoration: b == null
            ? null
            : BoxDecoration(
                border: Border.fromBorderSide(b),
                borderRadius: BorderRadius.circular(radius + b.width),
              ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: paint,
        ),
      ),
    );
  }
}

class _FlagPainter extends CustomPainter {
  const _FlagPainter(this.language, this.pixel);
  final Language language;
  final double? pixel;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = pixel;
    if (cell != null) {
      _paintBlocks(canvas, size, cell);
      return;
    }
    switch (language) {
      case Language.english:
        _unionJack(canvas, size);
      case Language.swedish:
        _sweden(canvas, size);
      case Language.german:
        _germany(canvas, size);
    }
  }

  /// Each block in the colour at its middle.
  void _paintBlocks(Canvas canvas, Size size, double cell) {
    final cols = (size.width / cell).round();
    final rows = (size.height / cell).round();
    final w = size.width / cols, h = size.height / rows;
    final paint = Paint()..isAntiAlias = false;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        paint.color = colorAt(language, (x + 0.5) / cols, (y + 0.5) / rows);
        // A hair larger, so no seams show when scaled.
        canvas.drawRect(Rect.fromLTWH(x * w, y * h, w + 0.5, h + 0.5), paint);
      }
    }
  }

  void _sweden(Canvas canvas, Size s) {
    // 16 × 10: the cross is 2 wide, its upright 5 from the hoist.
    final u = s.width / 16, v = s.height / 10;
    canvas
      ..drawRect(Offset.zero & s, Paint()..color = _seBlue)
      ..drawRect(
        Rect.fromLTWH(5 * u, 0, 2 * u, s.height),
        Paint()..color = _seYellow,
      )
      ..drawRect(
        Rect.fromLTWH(0, 4 * v, s.width, 2 * v),
        Paint()..color = _seYellow,
      );
  }

  void _germany(Canvas canvas, Size s) {
    final h = s.height / 3;
    for (final (i, c) in [_deBlack, _deRed, _deGold].indexed) {
      // Overlapping a little, so no background line shows between bands.
      canvas.drawRect(
        Rect.fromLTWH(0, i * h, s.width, h + 0.5),
        Paint()..color = c,
      );
    }
  }

  void _unionJack(Canvas canvas, Size s) {
    canvas.save();
    // In the flag's own 60 × 30 units.
    canvas.scale(s.width / 60, s.height / 30);
    const full = Rect.fromLTWH(0, 0, 60, 30);
    canvas.drawRect(full, Paint()..color = _ukBlue);
    final white = Paint()
      ..color = _white
      ..strokeWidth = 6;
    canvas
      ..drawLine(Offset.zero, const Offset(60, 30), white)
      ..drawLine(const Offset(0, 30), const Offset(60, 0), white);
    // The red diagonals, 2 wide, off-centre: below the white in the hoist
    // half and above it in the fly half (counterchanged).
    final red = Paint()
      ..color = _ukRed
      ..strokeWidth = 2;
    final n1 = const Offset(1, -2) / math.sqrt(5); // across ↘
    final n2 = const Offset(1, 2) / math.sqrt(5); // across ↗
    for (final (half, side) in [
      (const Rect.fromLTWH(0, 0, 30, 30), 1.0),
      (const Rect.fromLTWH(30, 0, 30, 30), -1.0),
    ]) {
      canvas
        ..save()
        ..clipRect(half)
        ..drawLine(n1 * -side, const Offset(60, 30) + n1 * -side, red)
        ..drawLine(
          const Offset(0, 30) + n2 * side,
          const Offset(60, 0) + n2 * side,
          red,
        )
        ..restore();
    }
    canvas
      ..drawRect(const Rect.fromLTWH(25, 0, 10, 30), Paint()..color = _white)
      ..drawRect(const Rect.fromLTWH(0, 10, 60, 10), Paint()..color = _white)
      ..drawRect(const Rect.fromLTWH(27, 0, 6, 30), Paint()..color = _ukRed)
      ..drawRect(const Rect.fromLTWH(0, 12, 60, 6), Paint()..color = _ukRed)
      ..restore();
  }

  @override
  bool shouldRepaint(_FlagPainter old) =>
      old.language != language || old.pixel != pixel;
}

const _seBlue = Color(0xFF006AA7);
const _seYellow = Color(0xFFFECC02);
const _deBlack = Color(0xFF000000);
const _deRed = Color(0xFFDD0000);
const _deGold = Color(0xFFFFCE00);
const _ukBlue = Color(0xFF012169);
const _ukRed = Color(0xFFC8102E);
const _white = Color(0xFFFFFFFF);

/// [language]'s flag at ([u], [v]), both 0–1 from the top left.
@visibleForTesting
Color colorAt(Language language, double u, double v) {
  switch (language) {
    case Language.swedish:
      final x = u * 16, y = v * 10;
      return (x >= 5 && x < 7) || (y >= 4 && y < 6) ? _seYellow : _seBlue;
    case Language.german:
      return v < 1 / 3 ? _deBlack : (v < 2 / 3 ? _deRed : _deGold);
    case Language.english:
      final x = u * 60, y = v * 30;
      if ((x - 30).abs() <= 3 || (y - 15).abs() <= 3) return _ukRed;
      if ((x - 30).abs() <= 5 || (y - 15).abs() <= 5) return _white;
      final s1 = (x - 2 * y) / math.sqrt(5); // from the ↘ diagonal
      final s2 = (x + 2 * y - 60) / math.sqrt(5); // from the ↗ diagonal
      final hoist = x < 30;
      if (hoist
          ? (s1 > -2 && s1 <= 0) || (s2 >= 0 && s2 < 2)
          : (s1 >= 0 && s1 < 2) || (s2 > -2 && s2 <= 0)) {
        return _ukRed;
      }
      if (s1.abs() <= 3 || s2.abs() <= 3) return _white;
      return _ukBlue;
  }
}
