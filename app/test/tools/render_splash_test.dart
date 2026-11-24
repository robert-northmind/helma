import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/theme/app_theme.dart';
import 'package:gpi_player/features/splash/presentation/widgets/splash_art.dart';
import 'package:path/path.dart' as path;

/// Writes assets/splash.png (640×480) from [SplashArt]:
///   GPI_WRITE_SPLASH=1 flutter test test/tools/render_splash_test.dart
/// Re-run setup_device.sh on the Pi afterwards to update the boot splash.
void main() {
  final write = Platform.environment['GPI_WRITE_SPLASH'] == '1';

  testWidgets('render splash.png', (tester) async {
    tester.view.physicalSize = const Size(640, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fonts = path.join(
      Platform.environment['FLUTTER_ROOT']!,
      'bin/cache/artifacts/material_fonts',
    );
    for (final (family, file) in [
      ('Roboto', 'Roboto-Bold.ttf'),
      ('MaterialIcons', 'MaterialIcons-Regular.otf'),
    ]) {
      final bytes = File(path.join(fonts, file)).readAsBytesSync();
      await (FontLoader(
        family,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          theme: Look.pocket.style.materialTheme(),
          home: const SplashArt(),
        ),
      ),
    );
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('assets/splash.png').writeAsBytes(png!.buffer.asUint8List());
      image.dispose();
    });
  }, skip: !write); // set GPI_WRITE_SPLASH=1 to write assets/splash.png
}
