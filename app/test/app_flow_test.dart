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
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/router/app_router.dart';
import 'package:gpi_player/features/splash/domain/app_ready_provider.dart';

import 'support/fonts.dart';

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

/// A home tile or shelf heading; Pocket writes home labels in capitals.
Finder _label(String text) =>
    find.textContaining(RegExp('^$text\$', caseSensitive: false));

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump(const Duration(milliseconds: 50)); // fake backend latency
}

/// A library a parent could make: names with characters that mean
/// something in a path.
class _OddNames extends FakeBackend {
  @override
  Future<Library> library() async => const Library(
    items: [
      LibraryItem(
        id: 'back in black?',
        title: 'Back in Black',
        kind: ItemKind.album,
        trackCount: 10,
        series: 'AC/DC & Friends #1?',
      ),
      LibraryItem(
        id: '100% hits',
        title: 'Highway',
        kind: ItemKind.album,
        trackCount: 9,
        series: 'AC/DC & Friends #1?',
      ),
    ],
  );

  @override
  Future<List<Track>> tracks(String itemId) async => [
    if (itemId == '100% hits')
      const Track(title: 'Highway Song', duration: Duration(minutes: 3)),
  ];
}

class _Empty extends FakeBackend {
  @override
  Future<Library> library() async => const Library();
}

Future<GlobalKey> _start(WidgetTester tester, FakeBackend backend) async {
  tester.view.physicalSize = const Size(640, 480);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await loadRealFonts();
  addTearDown(backend.dispose);
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: ProviderScope(
        overrides: [
          playerBackendProvider.overrideWithValue(backend),
          splashMinTimeProvider.overrideWithValue(Duration.zero),
          screenTransitionProvider.overrideWithValue(Duration.zero),
        ],
        child: const GpiApp(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return key;
}

void main() {
  testWidgets('a series and an item with odd names open and go back', (
    tester,
  ) async {
    await _start(tester, _OddNames());
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('AC/DC & Friends #1?'), findsOneWidget);
    expect(find.text('2 albums'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('AC/DC & Friends #1?'), findsOneWidget);
    expect(find.text('Back in Black'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.enter);
    // An album opens to its songs.
    await tester.pump(); // the fake's answer
    expect(find.text('Highway'), findsOneWidget);
    expect(find.text('Highway Song'), findsOneWidget);
    expect(find.text('3:00'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('AC/DC & Friends #1?'), findsOneWidget);
    expect(find.text('9 songs'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(_label('Music'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(_label('Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty shelves say how to fill them', (tester) async {
    final key = await _start(tester, _Empty());
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('No stories yet'), findsOneWidget);
    expect(
      find.textContaining(
        RegExp(r'Add some: Settings.*Manage library'),
        findRichText: true,
      ),
      findsOneWidget,
    );
    await _shot(tester, key, '11-empty');
    await _press(tester, LogicalKeyboardKey.enter); // nothing to open
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.home); // already here
    expect(find.text('No stories yet'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('No music yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('splash → home → shelves → now playing, no autoplay', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await loadRealFonts();

    final backend = FakeBackend()..parentPinValue = '0000';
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
    expect(
      find.image(const AssetImage('assets/splash/pocket.png')),
      findsOneWidget,
    );
    await _shot(tester, key, '01-splash');

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(_label('Stories'), findsOneWidget);
    expect(_label('Music'), findsOneWidget);
    expect(_label('Settings'), findsOneWidget);
    expect(
      backend.state.value.itemId,
      isNull,
      reason: 'never autoplay after boot',
    );
    await _shot(tester, key, '02-home');

    // Stories: the series played last comes first, as one cover.
    await _press(tester, LogicalKeyboardKey.enter);
    expect(_label('Stories'), findsOneWidget);
    expect(find.text('Conni'), findsOneWidget);
    expect(find.text('4 stories'), findsOneWidget);
    await _shot(tester, key, '03-stories');
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('A Trip to the Moon'), findsOneWidget);
    expect(find.text('6 chapters'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowLeft);

    // A opens the series on the episode played last; its episodes are in
    // their order.
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Conni'), findsOneWidget);
    expect(find.text('Folge 2: Conni lernt reiten'), findsOneWidget);
    expect(find.text('5 chapters'), findsOneWidget);
    await _shot(tester, key, '04-series');
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('Folge 3: Conni geht zelten'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('Folge 10: Conni backt Pizza'), findsOneWidget);

    // An episode's page and back: the series is still on that episode.
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Start from the beginning'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Conni'), findsOneWidget);
    expect(find.text('Folge 10: Conni backt Pizza'), findsOneWidget);

    // B leaves the series; opened again it is back on the latest episode.
    await _press(tester, LogicalKeyboardKey.escape);
    expect(_label('Stories'), findsOneWidget);
    expect(find.text('4 stories'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Folge 2: Conni lernt reiten'), findsOneWidget);
    // Home with nothing loaded: the stories.
    await _press(tester, LogicalKeyboardKey.home);
    expect(_label('Stories'), findsOneWidget);
    expect(find.text('4 stories'), findsOneWidget);

    // A story on its own, the last of the never played.
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(find.text('The Brave Little Fox'), findsOneWidget);
    expect(find.text('12 chapters'), findsOneWidget);

    // A opens the cover's page without playing; A again plays.
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Start from the beginning'), findsOneWidget);
    expect(find.textContaining('Now playing'), findsNothing);
    expect(backend.state.value.itemId, isNull);
    await _shot(tester, key, '05-item');
    await _press(tester, LogicalKeyboardKey.enter);
    expect(backend.state.value.playing, isTrue);
    expect(find.text('Chapter 1'), findsOneWidget);
    expect(find.textContaining('Now playing'), findsOneWidget);
    // X here is a no-op: one B still leaves the page.
    await _press(tester, LogicalKeyboardKey.keyX);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.textContaining('Now playing'), findsNothing);
    // On the shelf it is still selected, and now the first: played last.
    expect(find.text('The Brave Little Fox'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(find.text('Peppa Pig'), findsOneWidget, reason: 'wrapped: the last');
    expect(find.text('4 stories'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('The Brave Little Fox'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.textContaining('Now playing'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('Chapter 2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await _shot(tester, key, '06-now-playing');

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

    // B keeps playback state and returns to the shelf.
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('The Brave Little Fox'), findsOneWidget);
    expect(find.text('Chapter 2'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600)); // the strip settles
    await _shot(tester, key, '07-stories-loaded');

    // Back to home, into settings.
    await _press(tester, LogicalKeyboardKey.escape);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.arrowDown); // under Music
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Parent mode'), findsOneWidget);
    await _shot(tester, key, '08-settings');

    // Parent mode, behind its PIN: how a parent adds music. B returns.
    for (var i = 0; i < 3; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown);
    }
    await _press(tester, LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 50)); // the fake's answer
    expect(find.text('Enter the parent PIN'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await _press(tester, LogicalKeyboardKey.enter); // 0000
    }
    await tester.pump(const Duration(milliseconds: 50)); // the fake's answer
    expect(find.text('Manage library'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowDown); // past Timer
    await _press(tester, LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 50)); // the fake's answer
    expect(find.textContaining('Code: '), findsOneWidget);
    await _shot(tester, key, '09-manage-library');
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Wi-Fi'), findsOneWidget);
    // Home: the shelf of what is loaded, a story.
    await _press(tester, LogicalKeyboardKey.home);
    expect(_label('Stories'), findsOneWidget);
    expect(find.text('The Brave Little Fox'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(_label('Settings'), findsOneWidget);

    // X shows now playing from anywhere; B goes back there.
    await _press(tester, LogicalKeyboardKey.keyX);
    expect(find.text('Chapter 2'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(_label('Settings'), findsOneWidget);

    // Music: its own shelf, with an artist as a series.
    await _press(tester, LogicalKeyboardKey.arrowUp); // Settings → Music
    await _press(tester, LogicalKeyboardKey.enter);
    expect(_label('Music'), findsOneWidget);
    expect(find.text('Lullabies'), findsOneWidget, reason: 'played before');
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(find.text('The Jelly Beans'), findsOneWidget);
    expect(find.text('2 albums'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600)); // the strip settles
    await _shot(tester, key, '10-music');
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('The Jelly Beans'), findsOneWidget);
    expect(find.text('Jump Around'), findsOneWidget);
    expect(find.text('9 songs'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);

    // Opening another cover doesn't touch playback; A switches to it.
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(find.text('Summer Hits'), findsOneWidget, reason: "Spotify's");
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(find.text('Morning Songs'), findsOneWidget);
    // Its songs; picking one plays it and opens its page.
    await _press(tester, LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 50)); // the fake's answer
    expect(find.text('Song 1'), findsOneWidget);
    expect(find.text('Song 8'), findsOneWidget);
    expect(backend.state.value.itemId, 'fox', reason: 'still loaded, paused');
    await _shot(tester, key, '11-songs');
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 50)); // the player's answer
    expect(backend.state.value.itemId, 'songs');
    expect(backend.state.value.trackIndex, 2);
    expect(backend.state.value.playing, isTrue);
    expect(find.text('Song 3'), findsOneWidget);
    expect(find.text('Start from the beginning'), findsNothing);
    // B: back to the songs, the playing one marked.
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Song 8'), findsOneWidget);
    expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
    // Home: now the music.
    await _press(tester, LogicalKeyboardKey.home);
    expect(_label('Music'), findsOneWidget);
    expect(find.text('Morning Songs'), findsOneWidget);

    // The fox's page now shows where it will continue.
    await _press(tester, LogicalKeyboardKey.escape);
    await _press(tester, LogicalKeyboardKey.arrowLeft); // Music → Stories
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('The Brave Little Fox'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Continue'), findsOneWidget);
    expect(find.textContaining('Chapter 2 · '), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(backend.state.value.itemId, 'fox');
    expect(backend.state.value.trackIndex, 1);
    await _press(tester, LogicalKeyboardKey.enter); // pause: no timers left
    expect(backend.state.value.playing, isFalse);
    // Start: the home screen, from anywhere, playback unchanged.
    await _press(tester, LogicalKeyboardKey.space);
    expect(_label('Settings'), findsOneWidget);
    expect(backend.state.value.itemId, 'fox');
    expect(backend.state.value.playing, isFalse);
    expect(tester.takeException(), isNull);
    // Only the status bar's once-a-minute clock is left; unmount ends it.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50)); // fake latency
  });

  testWidgets('a cast from a phone opens now playing, once', (tester) async {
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
    expect(_label('Stories'), findsOneWidget);

    backend.castFromPhone();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1)); // slides up
    expect(find.text('Forest Friends'), findsOneWidget);

    // B closes it; the same album playing on doesn't open it again.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Forest Friends'), findsNothing);
    backend.castFromPhone();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Forest Friends'), findsNothing);
    backend.castEnds();
    await tester.pump(const Duration(seconds: 1));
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
    expect(_label('Stories'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(); // GoRouter applies the new location on the next frame
    await tester.pump(const Duration(milliseconds: 100)); // mid-slide
    expect(find.text('Conni'), findsOneWidget);
    expect(_label('Music'), findsOneWidget, reason: 'home still under it');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Conni'), findsNothing);
    expect(_label('Stories'), findsOneWidget);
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
    expect(find.text('Conni'), findsOneWidget);

    backend.screenOn.value = false;
    await tester.pump();
    expect(find.text('Conni'), findsNothing);

    backend.screenOn.value = true;
    await tester.pump();
    expect(find.text('Conni'), findsOneWidget, reason: 'same screen');
  });
}
