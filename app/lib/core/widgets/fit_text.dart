import 'package:flutter/widgets.dart';

/// [text] on one line in the first of [styles] that fits the width
/// (largest first); the last, scaled down, if none does. For short labels
/// whose length depends on the language ("Settings", "Einstellungen"), so
/// they never break inside a word. Steps can be sizes a pixel font stays
/// crisp at, or a narrower font of the same look. With [together], the
/// style is the first that fits all of them (each in the same width), so
/// labels side by side match.
class FitText extends StatelessWidget {
  const FitText(
    this.text, {
    super.key,
    required this.styles,
    this.together = const [],
    this.textAlign = TextAlign.center,
  });

  final String text;
  final List<TextStyle> styles;
  final List<String> together;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaler = MediaQuery.textScalerOf(context);
      final direction = Directionality.of(context);
      bool fitsOne(String t, TextStyle style) {
        final painter = TextPainter(
          text: TextSpan(text: t, style: style),
          textDirection: direction,
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        final fits = painter.width <= constraints.maxWidth;
        painter.dispose();
        return fits;
      }

      bool fits(TextStyle style) => fitsOne(text, style);
      final style = styles.firstWhere(
        (s) => fits(s) && together.every((t) => fitsOne(t, s)),
        orElse: () => styles.last,
      );
      final label = Text(
        text,
        style: style,
        maxLines: 1,
        softWrap: false,
        textAlign: textAlign,
      );
      return fits(style)
          ? label
          : FittedBox(fit: BoxFit.scaleDown, child: label);
    },
  );
}
