import 'package:flutter/widgets.dart';

import '../../widgets/scrolling_text.dart';

/// [text] on one line, cut with an ellipsis; scrolls once when too long.
Widget oneLine(String text, TextStyle style, {TextAlign? align}) =>
    ScrollingText(text, style: style, textAlign: align);

/// Where the selection is among [count] covers: a row of [dot]s, or
/// "3 of 40" in [overflowStyle] when more than [most] would not fit.
class PageDots extends StatelessWidget {
  const PageDots({
    super.key,
    required this.count,
    required this.selected,
    required this.dot,
    required this.overflowStyle,
    this.gap = 8,
  });

  final int count, selected;
  final Widget Function(bool selected) dot;
  final TextStyle overflowStyle;
  final double gap;

  static const most = 24;

  @override
  Widget build(BuildContext context) => count > most
      ? Text(
          '${selected + 1} of $count',
          textAlign: TextAlign.center,
          style: overflowStyle,
        )
      : Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: gap,
          children: [for (var i = 0; i < count; i++) dot(i == selected)],
        );
}
