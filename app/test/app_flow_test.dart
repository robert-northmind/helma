import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/app.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/router/app_router.dart';
import 'package:gpi_player/features/splash/domain/app_ready_provider.dart';
import 'package:path/path.dart' as path;

/// Real fonts so the screenshots in build/ are readable.
Future<void> _loadFonts() async {
  final sdk = Platform.environment['FLUTTER_ROOT'];
  if (sdk == null) return;
  final dir = path.join(sdk, 'bin/cache/artifacts/material_fonts');
  for (final (family, files) in [
    ('Roboto', ['Roboto-Regular.ttf', 'Roboto-Bold.ttf']),
    ('MaterialIcons', ['MaterialIcons-Regular.otf']),
  ]) {
    final loader = FontLoader(family);
    for (final f in files) {
      final file = File(path.join(dir, f));
      if (file.existsSync()) {
        loader.addFont(
          Future.value(ByteData.sublistView(file.readAsBytesSync())),
        );
      }
    }
    await loader.load();
  }
}

Future<void> _shot(WidgetTester tester, GlobalKey key, String name) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory('build/screens').create(recursive: true);
    await File('build/screens/$name.png')
        .writeAsBytes(png!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump(const Duration(milliseconds: 50)); // fake backend latency
}

void main() {
  testWidgets('splash → home → library → now playing, no autoplay', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _loadFonts();

    final backend = FakeBackend();
    addTearDown(backend.dispose);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: ProviderScope(
          overrides: [
            playerBackendProvider.overrideWithValue(backend),
            splashMinTimeProvider.overrideWithValue(
              const Duration(milliseconds: 100),
            ),
            screenTransitionProvider.overrideWithValue(Duration.zero),
          ],
          child: const GpiApp(),
        ),
      ),
    );
    expect(find.image(const AssetImage('assets/splash.png')), findsOneWidget);
    await _shot(tester, key, '1-splash');

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('Music'), findsOneWidget);
    expect(
      backend.state.value.itemId,
      isNull,
      reason: 'never autoplay after boot',
    );
    await _shot(tester, key, '2-home');

    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Morning Songs'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('The Brave Little Fox'), findsOneWidget);
    expect(find.text('12 chapters'), findsOneWidget);
    await _shot(tester, key, '3-library');

    // A opens the cover's page without playing; A again plays.
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Start from the beginning'), findsOneWidget);
    expect(find.text('NOW PLAYING'), findsNothing);
    expect(backend.state.value.itemId, isNull);
    await _shot(tester, key, '4-item');
    await _press(tester, LogicalKeyboardKey.enter);
    expect(backend.state.value.playing, isTrue);
    expect(find.text('Chapter 1'), findsOneWidget);
    expect(find.text('NOW PLAYING'), findsOneWidget);
    // X here is a no-op: one B still leaves the page.
    await _press(tester, LogicalKeyboardKey.keyX);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('NOW PLAYING'), findsNothing);
    expect(find.text('The Brave Little Fox'), findsOneWidget); // library
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('NOW PLAYING'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('Chapter 2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await _shot(tester, key, '5-now-playing');

    await _press(tester, LogicalKeyboardKey.enter);
    expect(backend.state.value.playing, isFalse);

    // Hold right: seeks within the chapter instead of skipping.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 50));
    expect(backend.state.value.trackIndex, 1);
    expect(
      backend.state.value.position,
      greaterThan(const Duration(seconds: 10)),
    );

    // B keeps playback state and returns to the library.
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('The Brave Little Fox'), findsOneWidget);
    expect(find.text('Chapter 2'), findsOneWidget);

    // Back to home, into settings, Home button jumps to the library.
    await _press(tester, LogicalKeyboardKey.escape);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Wi-Fi'), findsOneWidget);
    await _shot(tester, key, '6-settings');
    await _press(tester, LogicalKeyboardKey.home);
    expect(find.text('The Brave Little Fox'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Settings'), findsOneWidget);

    // X shows now playing from anywhere; B goes back there.
    await _press(tester, LogicalKeyboardKey.keyX);
    expect(find.text('Chapter 2'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Settings'), findsOneWidget);

    // Opening another cover doesn't touch playback; A switches to it.
    await _press(tester, LogicalKeyboardKey.arrowLeft); // Settings → Music
    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Start from the beginning'), findsOneWidget);
    expect(backend.state.value.itemId, 'fox', reason: 'still loaded, paused');
    await _press(tester, LogicalKeyboardKey.enter);
    expect(backend.state.value.itemId, 'songs');
    expect(find.text('Song 1'), findsOneWidget);

    // The fox's page now shows where it will continue.
    await _press(tester, LogicalKeyboardKey.escape);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Continue'), findsOneWidget);
    expect(find.textContaining('Chapter 2 · '), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(backend.state.value.itemId, 'fox');
    expect(backend.state.value.trackIndex, 1);
    await _press(tester, LogicalKeyboardKey.space); // pause: no timers left
    expect(backend.state.value.playing, isFalse);
    expect(tester.takeException(), isNull);
    // Only the status bar's once-a-minute clock is left; unmount ends it.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50)); // fake latency
  });

  testWidgets('screen transitions finish and leave one screen', (tester) async {
    tester.view.physicalSize = const Size(640, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final backend = FakeBackend();
    addTearDown(backend.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          playerBackendProvider.overrideWithValue(backend),
          splashMinTimeProvider.overrideWithValue(Duration.zero),
        ],
        child: const GpiApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Music'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(); // GoRouter applies the new location on the next frame
    await tester.pump(const Duration(milliseconds: 100)); // mid-slide
    expect(find.text('Morning Songs'), findsOneWidget);
    expect(find.text('Music'), findsOneWidget, reason: 'home still under it');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Morning Songs'), findsNothing);
    expect(find.text('Music'), findsOneWidget);
  });

  testWidgets('sleeping screen is black and keeps the screen below', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final backend = FakeBackend();
    addTearDown(backend.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          playerBackendProvider.overrideWithValue(backend),
          splashMinTimeProvider.overrideWithValue(Duration.zero),
          screenTransitionProvider.overrideWithValue(Duration.zero),
        ],
        child: const GpiApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Morning Songs'), findsOneWidget);

    backend.screenOn.value = false;
    await tester.pump();
    expect(find.text('Morning Songs'), findsNothing);

    backend.screenOn.value = true;
    await tester.pump();
    expect(find.text('Morning Songs'), findsOneWidget, reason: 'same screen');
  });
}
