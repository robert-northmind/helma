import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/widgets/scrolling_text.dart';

import '../../support/fonts.dart';

const _long = 'Åsa och Åke åker till Åre och Ängelholm för att äta ål';

void main() {
  setUpAll(loadRealFonts);

  Future<void> show(WidgetTester tester, String text, {bool active = true}) =>
      tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 200,
              child: ScrollingText(
                text,
                active: active,
                style: const TextStyle(fontFamily: 'Kanit', fontSize: 22),
              ),
            ),
          ),
        ),
      );

  /// How far the full line has slid left, or null when it isn't shown.
  double? slid(WidgetTester tester) {
    final line = find.byType(Transform);
    if (line.evaluate().isEmpty) return null;
    return -tester.widget<Transform>(line).transform.getTranslation().x;
  }

  testWidgets('a long name scrolls once to its end, then rests cut', (
    tester,
  ) async {
    await show(tester, _long);
    expect(find.text(_long), findsOneWidget);
    // Waits for the selection to rest.
    await tester.pump(ScrollingText.settle - const Duration(milliseconds: 10));
    expect(slid(tester), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(ScrollingText.fade + ScrollingText.holdStart);
    expect(slid(tester), 0);

    // Slides to the end and holds there.
    await tester.pump(const Duration(seconds: 1));
    final partWay = slid(tester)!;
    expect(partWay, closeTo(ScrollingText.speed, 1));
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    // Back to the cut line, and nothing left to draw.
    expect(slid(tester), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(find.text(_long), findsOneWidget);

    // Once: no second run.
    await tester.pump(const Duration(seconds: 10));
    expect(slid(tester), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('it slides exactly far enough to show the end', (tester) async {
    await show(tester, _long);
    await tester.pump(ScrollingText.settle);
    // Into the hold at the end.
    var max = 0.0;
    for (var i = 0; i < 400; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      max = [max, slid(tester) ?? 0].reduce((a, b) => a > b ? a : b);
    }
    final painter = TextPainter(
      text: const TextSpan(
        text: _long,
        style: TextStyle(fontFamily: 'Kanit', fontSize: 22),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    expect(max, closeTo(painter.width - 200 + 4, 0.5));
    painter.dispose();
  });

  testWidgets('a name that fits, or an inactive row, stays still', (
    tester,
  ) async {
    await show(tester, 'Åsa');
    await tester.pump(const Duration(seconds: 3));
    expect(slid(tester), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await show(tester, _long, active: false);
    await tester.pump(const Duration(seconds: 3));
    expect(slid(tester), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('landing again restarts it; leaving stops it', (tester) async {
    await show(tester, _long);
    await tester.pump(ScrollingText.settle);
    await tester.pump(const Duration(seconds: 2));
    expect(slid(tester), isNotNull);

    // Made inactive (the row is no longer selected): stops at once.
    await show(tester, _long, active: false);
    expect(slid(tester), isNull);
    // Selected again: waits, then plays from the start.
    await show(tester, _long);
    await tester.pump(ScrollingText.settle);
    await tester.pump(ScrollingText.fade);
    expect(slid(tester), 0);

    // New text mid-run: back to waiting.
    await show(tester, '$_long, igen');
    expect(slid(tester), isNull);
    await tester.pump(const Duration(seconds: 30));
  });
}
