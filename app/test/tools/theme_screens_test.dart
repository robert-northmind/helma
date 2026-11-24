import 'dart:async';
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
import 'package:gpi_player/core/theme/app_theme.dart';
import 'package:gpi_player/features/splash/domain/app_ready_provider.dart';

import '../support/fonts.dart';

/// Names as long as a parent might type, to show text is cut, not spilled.
/// The ids are the fake's own, so it can play them.
class _LongNames extends FakeBackend {
  static const _long =
      'The Extraordinarily Long Adventures of a Very Small Fox Who '
      'Wanted to See the Sea Before Winter Came to the Forest';

  @override
  String trackTitle(String itemId, int track, String title) =>
      '$title: In Which a Great Deal Happens and Then Some More';

  @override
  Future<Library> library() async => const Library(
    items: [
      LibraryItem(
        id: 'conni-1',
        title: _long,
        kind: ItemKind.audiobook,
        trackCount: 12,
        series: 'A Series Whose Name Goes On and On and On Without End',
        resumeTrack: 3,
        resumeTrackTitle: 'Chapter Four: In Which Nothing Much Happens at All',
        resumePosition: Duration(minutes: 3, seconds: 41),
      ),
      LibraryItem(
        id: 'conni-2',
        title: '$_long, Part Two',
        kind: ItemKind.audiobook,
        trackCount: 1,
        series: 'A Series Whose Name Goes On and On and On Without End',
      ),
      LibraryItem(
        id: 'songs',
        title: 'Songs for Rainy Afternoons and Very Long Car Journeys',
        kind: ItemKind.album,
        trackCount: 8,
      ),
    ],
  );
}

Future<GlobalKey> _start(
  WidgetTester tester,
  FakeBackend backend,
  Look look,
) async {
  tester.view.physicalSize = const Size(640, 480);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await loadRealFonts();
  backend.themeName = look.id;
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

/// Unmounts, with the fake player paused so its clock stops.
Future<void> _end(WidgetTester tester, FakeBackend backend) async {
  if (backend.state.value.playing) {
    unawaited(backend.togglePause());
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 50)); // fake latency
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyEvent(k);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

/// Walks the main screens in each look and writes
/// `build/screens/themes/<look>-<screen>.png`. Fails on any layout overflow.
void main() {
  for (final look in Look.values) {
    testWidgets('${look.id}: every screen lays out', (tester) async {
      final backend = FakeBackend();
      final key = await _start(tester, backend, look);

      Future<void> shot(String name) async {
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: name);
        // The look actually in use, not the fallback.
        final context = find.byType(Scaffold).evaluate().last;
        expect(HelmaStyle.of(context).look, look, reason: name);
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await Directory('build/screens/themes').create(recursive: true);
          await File('build/screens/themes/${look.id}-$name.png')
              .writeAsBytes(png!.buffer.asUint8List());
          image.dispose();
        });
      }

      await shot('1-home');
      await _press(tester, LogicalKeyboardKey.enter); // Stories
      await shot('2-stories');
      await _press(tester, LogicalKeyboardKey.arrowRight);
      await shot('3-stories-next');
      await _press(tester, LogicalKeyboardKey.enter); // a cover's page
      await shot('4-page');
      await _press(tester, LogicalKeyboardKey.enter); // play
      await tester.pump(const Duration(seconds: 3));
      await shot('5-now-playing');
      await _press(tester, LogicalKeyboardKey.escape);
      await _press(tester, LogicalKeyboardKey.escape);
      await _press(tester, LogicalKeyboardKey.escape); // home
      await _press(tester, LogicalKeyboardKey.arrowRight); // Music
      await _press(tester, LogicalKeyboardKey.enter);
      await shot('6-music');
      await _press(tester, LogicalKeyboardKey.enter); // an album's songs
      for (var i = 0; i < 6; i++) {
        await _press(tester, LogicalKeyboardKey.arrowDown); // scrolls
      }
      await shot('6b-songs');
      await _press(tester, LogicalKeyboardKey.escape);
      await _press(tester, LogicalKeyboardKey.escape);
      await _press(tester, LogicalKeyboardKey.arrowRight); // Settings
      await shot('7-home-settings');
      await _press(tester, LogicalKeyboardKey.enter);
      await _press(tester, LogicalKeyboardKey.arrowDown); // Theme
      await shot('8-settings');
      await _press(tester, LogicalKeyboardKey.arrowUp);
      await _press(tester, LogicalKeyboardKey.enter);
      await shot('9-manage-library');
      await _end(tester, backend);
    });

    testWidgets('${look.id}: long names are cut, not spilled', (tester) async {
      final backend = _LongNames();
      await _start(tester, backend, look);
      Future<void> check(String where) async {
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: where);
      }

      await _press(tester, LogicalKeyboardKey.enter); // Stories
      await check('shelf');
      await _press(tester, LogicalKeyboardKey.enter); // the series
      await check('series');
      await _press(tester, LogicalKeyboardKey.enter); // its page
      await check('page');
      await _press(tester, LogicalKeyboardKey.enter); // play
      await tester.pump(const Duration(seconds: 1));
      await check('now playing');
      await _press(tester, LogicalKeyboardKey.home); // Stories
      await _press(tester, LogicalKeyboardKey.escape);
      await _press(tester, LogicalKeyboardKey.arrowRight); // Music
      await _press(tester, LogicalKeyboardKey.enter);
      await _press(tester, LogicalKeyboardKey.enter); // the album's songs
      await check('songs');
      expect(find.textContaining('Song 1: In Which'), findsOneWidget);
      await _end(tester, backend);
    });
  }
}
