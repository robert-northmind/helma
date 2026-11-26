import 'dart:math';

import 'package:flutter/material.dart';

import '../domain/task.dart';
import 'learn_look.dart';

/// Draws a [Show] as large as its box allows. [mark]: how many of its
/// parts are lit while something is explained (things counted so far,
/// squares of a row).
class ShowView extends StatelessWidget {
  const ShowView(this.show, {super.key, this.mark});
  final Show show;
  final int? mark;

  @override
  Widget build(BuildContext context) => switch (show) {
    ShowNumeral(:final n) => FittedBox(
      child: Text('$n', style: LearnLook.type(100)),
    ),
    ShowLetter(:final letter) => FittedBox(
      child: Text(
        '$letter ${letter.toLowerCase()}',
        style: LearnLook.type(100),
      ),
    ),
    ShowPicture(:final word) => Picture(word),
    ShowClock(:final minutes, :final minuteHand) => ClockFace(
      minutes: minutes.toDouble(),
      minuteHand: minuteHand,
    ),
    ShowDots(:final n, :final picture) => _Things(
      n: n,
      picture: picture,
      mark: mark,
    ),
    ShowRow(:final from, :final to) => _NumberRow(
      from: from,
      to: to,
      mark: mark,
    ),
  };
}

/// A word's picture; a pale square if it is missing.
class Picture extends StatelessWidget {
  const Picture(this.word, {super.key});
  final String word;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/learn/pictures/$word.png',
    fit: BoxFit.contain,
    filterQuality: FilterQuality.medium,
    errorBuilder: (_, _, _) => const AspectRatio(
      aspectRatio: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: LearnLook.faint,
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
      ),
    ),
  );
}

/// Things to count, five to a row so six shows as five and one. While
/// counting aloud the counted ones are ringed and the rest are pale.
class _Things extends StatelessWidget {
  const _Things({required this.n, this.picture, this.mark});
  final int n;
  final String? picture;
  final int? mark;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final rows = (n / 5).ceil();
      final cell = min(
        box.maxWidth / min(n, 5),
        box.maxHeight / rows,
      ).clamp(8.0, 104.0);
      Widget thing(int i) {
        final counted = mark == null || i < mark!;
        return Container(
          width: cell,
          height: cell,
          padding: EdgeInsets.all(cell * 0.08),
          decoration: mark != null && i < mark!
              ? BoxDecoration(
                  shape: BoxShape.circle,
                  color: LearnLook.sun.withValues(alpha: 0.55),
                )
              : null,
          child: Opacity(
            opacity: counted ? 1 : 0.3,
            child: picture != null
                ? Picture(picture!)
                : Padding(
                    padding: EdgeInsets.all(cell * 0.1),
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: LearnLook.tomato,
                      ),
                    ),
                  ),
          ),
        );
      }

      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var row = 0; row < rows; row++)
            SizedBox(
              // The second row starts under the first: five and some.
              width: cell * min(n, 5),
              child: Row(
                children: [
                  for (var i = row * 5; i < min(n, row * 5 + 5); i++) thing(i),
                ],
              ),
            ),
        ],
      );
    },
  );
}

/// Numbers in squares, then an empty one: what comes next? Lit squares
/// are yellow; lit past the last number, the empty one shows its own.
class _NumberRow extends StatelessWidget {
  const _NumberRow({required this.from, required this.to, this.mark});
  final int from, to;
  final int? mark;

  @override
  Widget build(BuildContext context) {
    final count = to - from + 1;
    final answered = (mark ?? 0) > count;
    return FittedBox(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i <= count; i++)
            Container(
              width: 84,
              height: 84,
              margin: const EdgeInsets.symmetric(horizontal: 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: i < (mark ?? 0) ? LearnLook.sun : LearnLook.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: LearnLook.ink, width: 4),
              ),
              child: Text(
                i < count
                    ? '${from + i}'
                    : answered
                    ? '${to + 1}'
                    : '?',
                style: LearnLook.type(
                  52,
                  color: i < count || answered
                      ? LearnLook.ink
                      : LearnLook.tomato,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A clock face. [minutes] since twelve sets both hands the way a real
/// clock moves them: the short red hour hand creeps on while the long
/// blue minute hand goes round, so at half past it is halfway to the next
/// number.
class ClockFace extends StatelessWidget {
  const ClockFace({super.key, required this.minutes, this.minuteHand = true});
  final double minutes;
  final bool minuteHand;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: CustomPaint(painter: _ClockPainter(minutes, minuteHand)),
  );
}

class _ClockPainter extends CustomPainter {
  _ClockPainter(this.minutes, this.minuteHand);
  final double minutes;
  final bool minuteHand;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas
      ..drawCircle(c, r * 0.97, Paint()..color = LearnLook.ink)
      ..drawCircle(c, r * 0.9, Paint()..color = LearnLook.card);
    for (var h = 1; h <= 12; h++) {
      final a = h * pi / 6;
      final text = TextPainter(
        text: TextSpan(text: '$h', style: LearnLook.type(r * 0.24)),
        textDirection: TextDirection.ltr,
      )..layout();
      final at = c + Offset(sin(a), -cos(a)) * (r * 0.72);
      text.paint(canvas, at - text.size.center(Offset.zero));
    }
    void hand(double turn, double length, double width, Color color) {
      final a = turn * 2 * pi;
      canvas.drawLine(
        c - Offset(sin(a), -cos(a)) * (r * 0.08),
        c + Offset(sin(a), -cos(a)) * (r * length),
        Paint()
          ..color = color
          ..strokeWidth = r * width
          ..strokeCap = StrokeCap.round,
      );
    }

    if (minuteHand) hand(minutes / 60, 0.78, 0.055, LearnLook.sky);
    hand(minutes / 720, 0.5, 0.1, LearnLook.tomato);
    canvas.drawCircle(c, r * 0.07, Paint()..color = LearnLook.ink);
  }

  @override
  bool shouldRepaint(_ClockPainter old) =>
      old.minutes != minutes || old.minuteHand != minuteHand;
}

/// A choice in a game: a white card. The cursor's card is lifted with a
/// dark frame; a card that is pointed out turns green; one that was
/// tried and wrong fades away.
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({
    super.key,
    required this.child,
    this.selected = false,
    this.lit = false,
    this.gone = false,
    this.band,
  });
  final Widget child;
  final bool selected, lit, gone;

  /// A colour along the top (the Learn screen's topics).
  final Color? band;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    duration: const Duration(milliseconds: 200),
    opacity: gone ? 0.25 : 1,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      transform: Matrix4.translationValues(0, selected ? -8 : 0, 0),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: lit ? const Color(0xFFD5F2E3) : LearnLook.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: lit
              ? LearnLook.teal
              : selected
              ? LearnLook.ink
              : LearnLook.faint,
          width: selected || lit ? 6 : 3,
          strokeAlign: BorderSide.strokeAlignOutside,
        ),
        boxShadow: [
          if (selected)
            const BoxShadow(color: LearnLook.faint, offset: Offset(0, 10)),
        ],
      ),
      child: Column(
        children: [
          if (band != null) Container(height: 12, color: band),
          Expanded(
            child: Padding(padding: const EdgeInsets.all(10), child: child),
          ),
        ],
      ),
    ),
  );
}
