import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

/// Debug builds only: the VM service extension `ext.helma.screenshot`
/// returns `{"png": <base64>}` of what the app draws, at the panel's
/// 640×480 scaled to the window. For checking screens on the Mac, where
/// `flutter screenshot` doesn't work for desktop apps.
void registerScreenshotExtension() {
  if (!kDebugMode) return;
  developer.registerExtension('ext.helma.screenshot', (_, _) async {
    final view = RendererBinding.instance.renderViews.first;
    final layer = view.debugLayer! as OffsetLayer;
    final dpr = view.flutterView.devicePixelRatio;
    final image = await layer.toImage(
      Offset.zero & (view.size * dpr),
      pixelRatio: 1,
    );
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return developer.ServiceExtensionResponse.result(
      jsonEncode({'png': base64Encode(png!.buffer.asUint8List())}),
    );
  });
}
