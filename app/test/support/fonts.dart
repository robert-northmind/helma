import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;

/// Real fonts, so text takes the room it does on the device and the
/// screenshots in build/ are readable. (The test font is much wider.)
/// Roboto from the SDK, and every family in the app's FontManifest.json
/// (the looks' fonts and Material icons), so this follows pubspec.yaml.
Future<void> loadRealFonts() async {
  // Fonts stay registered for the rest of the test file.
  if (_loaded) return;
  _loaded = true;
  final sdk = Platform.environment['FLUTTER_ROOT'];
  if (sdk != null) {
    final dir = path.join(sdk, 'bin/cache/artifacts/material_fonts');
    final roboto = FontLoader('Roboto');
    for (final f in ['Roboto-Regular.ttf', 'Roboto-Bold.ttf']) {
      final file = File(path.join(dir, f));
      if (file.existsSync()) {
        roboto.addFont(
          Future.value(ByteData.sublistView(file.readAsBytesSync())),
        );
      }
    }
    await roboto.load();
  }
  final manifest = jsonDecode(
    await rootBundle.loadString('FontManifest.json', cache: false),
  ) as List<Object?>;
  for (final entry in manifest.cast<Map<String, Object?>>()) {
    final family = entry['family']! as String;
    final loader = FontLoader(family);
    for (final font in (entry['fonts']! as List).cast<Map<String, Object?>>()) {
      loader.addFont(rootBundle.load(font['asset']! as String));
    }
    await loader.load();
  }
}

var _loaded = false;
