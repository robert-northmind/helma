import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// A small round bird facing right, 48×34 at [scale] 1: [body] colour, a dark
/// beak, wing and eye.
class Bird extends StatelessWidget {
  const Bird({super.key, required this.body, this.scale = 1, this.ink});

  final Color body;
  final double scale;

  /// Beak, wing and eye; dark green by default.
  final Color? ink;

  static const size = Size(48, 34);

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: size * scale,
    painter: _BirdPainter(body, ink ?? const Color(0xff14302d)),
  );
}

class _BirdPainter extends CustomPainter {
  _BirdPainter(this.body, this.ink);
  final Color body, ink;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / Bird.size.width;
    canvas
      ..scale(s)
      ..translate(6, 0);
    final bodyPath = Path()
      ..moveTo(0, 18)
      ..cubicTo(0, 8, 9, 2, 20, 2)
      ..cubicTo(27, 2, 32, 6, 33, 12)
      ..cubicTo(33, 24, 23, 32, 9, 32)
      ..lineTo(-6, 32)
      ..lineTo(1, 25)
      ..cubicTo(0, 23, 0, 21, 0, 18)
      ..close();
    final beak = Path()
      ..moveTo(32, 8)
      ..lineTo(42, 11)
      ..lineTo(33, 16)
      ..close();
    final wing = Path()
      ..moveTo(6, 18)
      ..cubicTo(12, 11, 23, 12, 26, 20)
      ..cubicTo(19, 26, 10, 25, 6, 18)
      ..close();
    canvas
      ..drawPath(bodyPath, Paint()..color = body)
      ..drawPath(beak, Paint()..color = ink)
      ..drawPath(wing, Paint()..color = ink.withValues(alpha: 0.22))
      ..drawCircle(const Offset(25, 10), 2.6, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_BirdPainter old) => old.body != body || old.ink != ink;
}

/// Simple flat icons on a 100×100 grid: an open book, a pair of notes,
/// what the learning games are about (an A block, a 1 block and a clock),
/// a gear.
enum Motif { book, note, learn, gear }

class MotifIcon extends StatelessWidget {
  const MotifIcon(
    this.motif, {
    super.key,
    required this.color,
    required this.size,
    this.hole,
  });

  final Motif motif;
  final Color color;
  final double size;

  /// The gear's hole, and the letters and hands cut into the learning
  /// icon; left out if null.
  final Color? hole;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _MotifPainter(motif, color, hole),
  );
}

class _MotifPainter extends CustomPainter {
  _MotifPainter(this.motif, this.color, this.hole);
  final Motif motif;
  final Color color;
  final Color? hole;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final p = Paint()..color = color;
    switch (motif) {
      case Motif.book:
        for (final m in [1.0, -1.0]) {
          double x(double v) => m > 0 ? v : 100 - v;
          canvas.drawPath(
            Path()
              ..moveTo(x(8), 26)
              ..cubicTo(x(22), 21, x(37), 22, x(47), 30)
              ..lineTo(x(47), 80)
              ..cubicTo(x(37), 72, x(22), 71, x(8), 76)
              ..close(),
            p,
          );
        }
      case Motif.note:
        canvas
          ..drawPath(
            Path()
              ..moveTo(38, 20)
              ..lineTo(78, 11)
              ..lineTo(78, 22)
              ..lineTo(38, 31)
              ..close(),
            p,
          )
          ..drawRect(const Rect.fromLTWH(38, 20, 7, 52), p)
          ..drawRect(const Rect.fromLTWH(71, 11, 7, 51), p)
          ..drawOval(
            Rect.fromCenter(
              center: const Offset(33, 72),
              width: 24,
              height: 20,
            ),
            p,
          )
          ..drawOval(
            Rect.fromCenter(
              center: const Offset(66, 62),
              width: 24,
              height: 20,
            ),
            p,
          );
      case Motif.learn:
        canvas
          ..drawRRect(
            RRect.fromLTRBR(4, 4, 46, 46, const Radius.circular(7)),
            p,
          )
          ..drawRRect(
            RRect.fromLTRBR(54, 4, 96, 46, const Radius.circular(7)),
            p,
          )
          ..drawCircle(const Offset(50, 74), 23, p);
        if (hole != null) {
          final cut = Paint()
            ..color = hole!
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round;
          canvas
            // A
            ..drawPath(
              Path()
                ..moveTo(14, 38)
                ..lineTo(25, 12)
                ..lineTo(36, 38)
                ..moveTo(18.5, 29)
                ..lineTo(31.5, 29),
              cut,
            )
            // 1
            ..drawPath(
              Path()
                ..moveTo(67, 21)
                ..lineTo(77, 12)
                ..lineTo(77, 38),
              cut,
            )
            // Three o'clock.
            ..drawPath(
              Path()
                ..moveTo(50, 59)
                ..lineTo(50, 74)
                ..lineTo(61, 74),
              cut,
            );
        }
      case Motif.gear:
        final c = const Offset(50, 50);
        for (var k = 0; k < 8; k++) {
          canvas
            ..save()
            ..translate(50, 50)
            ..rotate(k * math.pi / 4)
            ..translate(-50, -50)
            ..drawRRect(
              RRect.fromLTRBR(43, 8, 57, 28, const Radius.circular(3)),
              p,
            )
            ..restore();
        }
        canvas.drawPath(
          Path.combine(
            PathOperation.difference,
            Path()..addOval(Rect.fromCircle(center: c, radius: 28)),
            Path()..addOval(Rect.fromCircle(center: c, radius: 12)),
          ),
          p,
        );
        if (hole != null) canvas.drawCircle(c, 12, Paint()..color = hole!);
    }
  }

  @override
  bool shouldRepaint(_MotifPainter old) =>
      old.motif != motif || old.color != color || old.hole != hole;
}
