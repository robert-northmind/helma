import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/theme/look.dart';
import 'package:gpi_player/features/splash/presentation/splash_screen.dart';
import 'package:gpi_player/features/splash/presentation/widgets/splash_art.dart';

import '../support/fonts.dart';

/// Writes `assets/splash/<look>.png` (640×480) from [SplashArt], one per look:
///   GPI_WRITE_SPLASH=1 flutter test test/tools/render_splash_test.dart
/// Re-run setup_device.sh on the Pi afterwards to update the boot splash.
void main() {
  final write = Platform.environment['GPI_WRITE_SPLASH'] == '1';

  for (final look in Look.values) {
    testWidgets('render ${look.id} splash', (tester) async {
      tester.view.physicalSize = const Size(640, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadRealFonts();
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: look.style.materialTheme(),
            home: SplashArt(look),
          ),
        ),
      );
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(splashAsset(look)).writeAsBytes(png!.buffer.asUint8List());
        image.dispose();
      });
    }, skip: !write); // set GPI_WRITE_SPLASH=1 to write assets/splash/
  }
}
