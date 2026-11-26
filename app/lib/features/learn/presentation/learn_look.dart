import 'dart:math';

import 'package:flutter/material.dart';

/// How the learning games look: their own thing, the same in every look
/// of the player. Warm paper, dark ink, four bright colours, and Andika, a
/// typeface drawn for children learning to read (its a, g, l and 1 are
/// the shapes they learn to write).
abstract final class LearnLook {
  static const paper = Color(0xFFFFF3D6);
  static const card = Color(0xFFFFFFFF);
  static const ink = Color(0xFF23304F);
  static const tomato = Color(0xFFEE5A44);
  static const sun = Color(0xFFFFC233);
  static const teal = Color(0xFF16A394);
  static const sky = Color(0xFF4E9FE5);
  static const faint = Color(0x3323304F);

  static TextStyle type(
    double size, {
    Color color = ink,
    FontWeight weight = FontWeight.w700,
  }) => TextStyle(
    fontFamily: 'Andika',
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: 1.1,
  );
}

/// A learning screen: the whole 640×480 in paper, [child] above a row of
/// [hints].
class LearnPage extends StatelessWidget {
  const LearnPage({super.key, required this.child, this.hints = const []});
  final Widget child;
  final List<Widget> hints;

  @override
  Widget build(BuildContext context) => Material(
    color: LearnLook.paper,
    child: Stack(
      fit: StackFit.expand,
      children: [
        const RepaintBoundary(child: CustomPaint(painter: _Confetti())),
        Column(
          children: [
            Expanded(child: child),
            SizedBox(
              height: 44,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: hints,
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// A few pale shapes on the paper, always the same.
class _Confetti extends CustomPainter {
  const _Confetti();

  @override
  void paint(Canvas canvas, Size size) {
    final random = Random(7);
    const colors = [
      LearnLook.sun,
      LearnLook.sky,
      LearnLook.tomato,
      LearnLook.teal,
    ];
    for (var i = 0; i < 26; i++) {
      final at = Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * size.height,
      );
      final paint = Paint()..color = colors[i % 4].withValues(alpha: 0.13);
      i.isEven
          ? canvas.drawCircle(at, 6 + random.nextDouble() * 10, paint)
          : canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromCenter(center: at, width: 18, height: 18),
                const Radius.circular(5),
              ),
              paint,
            );
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => false;
}

/// A pad button and a picture of what it does: for a child, no words.
class LearnHint extends StatelessWidget {
  const LearnHint(this.button, this.icon, {super.key});
  final String button;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      PadBadge(button, size: 26),
      const SizedBox(width: 6),
      Icon(icon, size: 26, color: LearnLook.ink),
    ],
  );
}

/// A pad button: its letter in a dark disc.
class PadBadge extends StatelessWidget {
  const PadBadge(this.button, {super.key, this.size = 40});
  final String button;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      color: LearnLook.ink,
    ),
    child: Text(
      button,
      style: LearnLook.type(size * 0.55, color: LearnLook.paper),
    ),
  );
}

/// The hints every game has: Y says it again, B goes back.
const gameHints = [
  LearnHint('Y', Icons.volume_up_rounded),
  LearnHint('B', Icons.arrow_back_rounded),
];

/// Where a round is: a dot for each question, the answered ones filled.
class Pips extends StatelessWidget {
  const Pips({super.key, required this.total, required this.done});
  final int total, done;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < total; i++)
        Container(
          width: 14,
          height: 14,
          margin: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i < done ? LearnLook.teal : null,
            border: Border.all(
              color: i < done ? LearnLook.teal : LearnLook.faint,
              width: 3,
            ),
          ),
        ),
    ],
  );
}

/// The games' companion: a round yellow face. It marks the place on the
/// number track and says hello and goodbye.
class Buddy extends StatelessWidget {
  const Buddy({super.key, this.size = 48});
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: const _BuddyPainter());
}

class _BuddyPainter extends CustomPainter {
  const _BuddyPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final ink = Paint()..color = LearnLook.ink;
    canvas
      ..drawCircle(const Offset(50, 50), 46, ink)
      ..drawCircle(const Offset(50, 50), 40, Paint()..color = LearnLook.sun)
      ..drawCircle(const Offset(36, 42), 6, ink)
      ..drawCircle(const Offset(64, 42), 6, ink)
      ..drawCircle(
        const Offset(26, 58),
        7,
        Paint()..color = LearnLook.tomato.withValues(alpha: 0.5),
      )
      ..drawCircle(
        const Offset(74, 58),
        7,
        Paint()..color = LearnLook.tomato.withValues(alpha: 0.5),
      )
      ..drawArc(
        const Rect.fromLTRB(34, 44, 66, 74),
        0.15 * pi,
        0.7 * pi,
        false,
        Paint()
          ..color = LearnLook.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round,
      );
  }

  @override
  bool shouldRepaint(_BuddyPainter old) => false;
}

/// The end of a round: the companion, a star for each round of the visit
/// so far, and A to go on. Nothing is scored.
class RoundDone extends StatelessWidget {
  const RoundDone({super.key, required this.rounds, required this.of});
  final int rounds, of;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const Buddy(size: 150),
      const SizedBox(height: 22),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < of; i++)
            Icon(
              i < rounds ? Icons.star_rounded : Icons.star_outline_rounded,
              size: 52,
              color: i < rounds ? LearnLook.sun : LearnLook.faint,
            ),
        ],
      ),
      const SizedBox(height: 22),
      const PadBadge('A'),
    ],
  );
}
