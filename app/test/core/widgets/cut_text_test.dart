import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/widgets/cut_text.dart';

import '../../support/fonts.dart';

void main() {
  testWidgets('cut text keeps the ring of Å above its box', (tester) async {
    tester.view.physicalSize = const Size(300, 100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadRealFonts();
    // Grandstander's ring of Å reaches above its line box.
    const style = TextStyle(
      fontFamily: 'Grandstander',
      fontSize: 32,
      color: Color(0xff000000),
    );
    final boundary = GlobalKey(), text = GlobalKey();

    /// Dark pixels in the rows above the text's box.
    Future<int> inkAbove(Widget Function(Key key) build) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(
            key: boundary,
            child: Container(
              color: const Color(0xffffffff),
              padding: const EdgeInsets.only(top: 40, left: 10),
              alignment: Alignment.topLeft,
              child: SizedBox(width: 200, child: build(text)),
            ),
          ),
        ),
      );
      final top = tester.getTopLeft(find.byKey(text)).dy.floor();
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      late ByteData bytes;
      await tester.runAsync(() async {
        final image = await render.toImage();
        bytes = (await image.toByteData())!;
        image.dispose();
      });
      var ink = 0;
      for (var y = 0; y < top; y++) {
        for (var x = 0; x < 300; x++) {
          if (bytes.getUint8((y * 300 + x) * 4) < 128) ink++;
        }
      }
      return ink;
    }

    const long = 'Åsa och Åke åker till Åre och Ängelholm';
    // Plain Text, cut: Flutter clips it to its box, the ring goes.
    final clipped = await inkAbove(
      (key) => Text(
        long,
        key: key,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    expect(clipped, 0);
    expect(
      await inkAbove((key) => CutText(long, key: key, style: style)),
      greaterThan(0),
    );
    // Not cut: drawn as a plain Text, which isn't clipped.
    final whole = await inkAbove((key) => Text('Åsa', key: key, style: style));
    expect(whole, greaterThan(0));
    expect(
      await inkAbove((key) => CutText('Åsa', key: key, style: style)),
      whole,
    );
    expect(find.text('Åsa'), findsOneWidget);
  });
}
