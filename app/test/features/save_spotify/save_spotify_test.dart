import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/app.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/router/app_router.dart';
import 'package:gpi_player/core/widgets/spotify_mark.dart';
import 'package:gpi_player/features/save_spotify/presentation/save_spotify_view_model.dart';
import 'package:gpi_player/features/splash/domain/app_ready_provider.dart';

import '../../support/fonts.dart';

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump(const Duration(milliseconds: 50)); // fake backend latency
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _start(WidgetTester tester, FakeBackend backend) async {
  tester.view.physicalSize = const Size(640, 480);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await loadRealFonts();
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
}

/// Unmounts, with the fake player paused so its clock stops.
Future<void> _end(WidgetTester tester, FakeBackend backend) async {
  if (backend.state.value.playing) {
    unawaited(backend.togglePause());
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  group('view model', () {
    late FakeBackend backend;
    late ProviderContainer container;

    setUp(() {
      backend = FakeBackend(latency: Duration.zero)
        ..spotifySaveTime = Duration.zero;
      container = ProviderContainer(
        overrides: [playerBackendProvider.overrideWithValue(backend)],
      );
      addTearDown(() async {
        if (backend.state.value.playing) await backend.togglePause();
        container.dispose();
        backend.dispose();
      });
    });

    /// Opens the save steps once the library and Spotify are read.
    Future<ProviderSubscription<SaveSpotifyUiState>> open() async {
      await container.read(libraryProvider.future);
      container.listen(spotifyProvider, (_, _) {});
      await container.read(spotifyProvider.future);
      return container.listen(saveSpotifyViewModelProvider, (_, _) {});
    }

    SaveSpotifyActions actions() =>
        container.read(saveSpotifyViewModelProvider.notifier);

    test('the suggested shelf, then its series and a new one', () async {
      backend.castFromPhone();
      final sub = await open();
      expect(sub.read().step, SaveStep.kind);
      expect(sub.read().title, 'Forest Friends');
      expect(sub.read().kind, ItemKind.album, reason: "the service's guess");

      actions().confirm();
      expect(sub.read().step, SaveStep.series);
      expect(sub.read().series, const [
        NoSeries(),
        ExistingSeries('The Jelly Beans'),
        NewSeries('The Acorns'),
      ]);
      expect(sub.read().selected, 0);

      // B: back to the shelves; stories have other series.
      expect(actions().back(), isTrue);
      actions().moveSelection(-1);
      expect(sub.read().kind, ItemKind.audiobook);
      actions().moveSelection(-1); // stops at the first
      expect(sub.read().kind, ItemKind.audiobook);
      actions().confirm();
      expect(sub.read().series, const [
        NoSeries(),
        ExistingSeries('Conni'),
        ExistingSeries('Peppa Pig'),
        NewSeries('The Acorns'),
      ]);
      actions().moveSelection(9); // stops at the last
      expect(sub.read().selected, 3);
      expect(actions().back(), isTrue);
      expect(actions().back(), isFalse, reason: 'the first step: B closes');
    });

    test("an artist's series on the shelf is preselected, not offered as "
        'new', () async {
      backend.castFromPhone(
        const SpotifyPlaying(
          uri: 'spotify:album:x',
          title: 'Bouncy',
          saveable: true,
          artist: 'the jelly beans',
        ),
      );
      final sub = await open();
      actions().confirm();
      expect(sub.read().series, const [
        NoSeries(),
        ExistingSeries('The Jelly Beans'),
      ]);
      expect(sub.read().selected, 1);
    });

    test(
      'an audiobook is suggested as a story; no artist, no new series',
      () async {
        backend.castFromPhone(
          const SpotifyPlaying(
            uri: 'spotify:show:x',
            title: 'A Story',
            saveable: true,
            kind: ItemKind.audiobook,
          ),
        );
        final sub = await open();
        expect(sub.read().kind, ItemKind.audiobook);
        actions().confirm();
        expect(sub.read().series.whereType<NewSeries>(), isEmpty);
      },
    );

    test('saving puts it on the shelf and plays on as the item', () async {
      backend.castFromPhone();
      await backend.nextTrack();
      final sub = await open();
      actions().confirm();
      actions().moveSelection(2); // New series: The Acorns
      actions().confirm();
      expect(sub.read().step, SaveStep.saving);
      expect(actions().back(), isTrue, reason: "saving can't be stopped");
      expect(sub.read().step, SaveStep.saving);
      await pumpEventQueue();
      expect(sub.read().step, SaveStep.done);

      final state = backend.state.value;
      expect(state.itemId, 'spotify-1');
      expect(state.trackIndex, 1, reason: 'where it was');
      expect(state.trackCount, 6);
      expect(state.playing, isTrue);
      final saved = (await backend.library()).items.firstWhere(
        (i) => i.id == 'spotify-1',
      );
      expect(saved.title, 'Forest Friends');
      expect(saved.kind, ItemKind.album);
      expect(saved.series, 'The Acorns');
      expect(saved.source, ItemSource.spotify);
      final spotify = await backend.spotify();
      expect(spotify.playing?.itemId, 'spotify-1');
    });

    test('a failed save can be tried again; others only go back', () async {
      backend.castFromPhone();
      backend.spotifySaveError = SpotifySaveError.failed;
      final sub = await open();
      actions().confirm();
      actions().moveSelection(1);
      actions().confirm();
      await pumpEventQueue();
      expect(sub.read().step, SaveStep.failed);
      expect(sub.read().error, SpotifySaveError.failed);

      backend.spotifySaveError = SpotifySaveError.unavailable;
      actions().confirm(); // A: the series again, as it was
      expect(sub.read().step, SaveStep.series);
      expect(sub.read().selected, 1);
      actions().confirm();
      await pumpEventQueue();
      expect(sub.read().error, SpotifySaveError.unavailable);
      actions().confirm(); // nothing to try again
      expect(sub.read().step, SaveStep.failed);
      expect(actions().back(), isFalse);
      expect(backend.state.value.itemId, isNull);
    });

    test('nothing to save: says so', () async {
      final sub = await open();
      expect(sub.read().step, SaveStep.failed);
      expect(sub.read().error, SpotifySaveError.nothingPlaying);
    });

    test('already saved counts as saved', () async {
      await backend.play('summer'); // Spotify's, on the shelf
      expect(
        await backend.saveSpotify(kind: ItemKind.album),
        'summer',
        reason: 'the item it already is',
      );
    });
  });

  testWidgets('a cast album: shown in now playing, saved with Y', (
    tester,
  ) async {
    final backend = FakeBackend();
    await _start(tester, backend);
    backend.castFromPhone();
    await tester.pump(const Duration(milliseconds: 50));

    // X from home: what the phone started, like an item, with Y to save.
    await _press(tester, LogicalKeyboardKey.keyX);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Forest Friends'), findsOneWidget);
    expect(find.text('Song 1'), findsOneWidget);
    expect(find.text('The Acorns'), findsOneWidget);
    expect(find.textContaining('Now playing'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.byType(PixelSpotifyMark), findsOneWidget);

    // The normal controls work on it.
    await _press(tester, LogicalKeyboardKey.enter);
    expect(backend.state.value.playing, isFalse);
    expect(find.textContaining('Paused'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(backend.state.value.playing, isTrue);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Song 2'), findsOneWidget);

    // Y: first the shelf (Music suggested), then the series.
    await _press(tester, LogicalKeyboardKey.keyY);
    expect(find.text('Where does it go?'), findsOneWidget);
    expect(find.text('Forest Friends'), findsOneWidget);
    expect(find.text('Stories'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.keyX); // nothing: stays
    expect(find.text('Where does it go?'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('In a series?'), findsOneWidget);
    expect(find.text('No series'), findsOneWidget);
    expect(find.text('The Jelly Beans'), findsOneWidget);
    expect(find.text('New series: The Acorns'), findsOneWidget);
    // B goes a step back, A forward again.
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Where does it go?'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.arrowDown); // The Jelly Beans
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Saving…'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape); // waits
    expect(find.text('Saving…'), findsOneWidget);

    // Saved: back on now playing, now the item, nothing left to save.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Saving…'), findsNothing);
    expect(find.text('Forest Friends'), findsOneWidget);
    expect(find.text('Song 2'), findsOneWidget);
    expect(find.text('2 of 6'), findsOneWidget);
    expect(find.text('Save'), findsNothing);
    expect(backend.state.value.itemId, 'spotify-1');
    expect(backend.state.value.playing, isTrue);
    await _press(tester, LogicalKeyboardKey.keyY); // nothing to save
    expect(find.text('Where does it go?'), findsNothing);

    // Home: its shelf, in the series picked, with Spotify's mark.
    await _press(tester, LogicalKeyboardKey.home);
    await tester.pumpAndSettle();
    expect(find.text('The Jelly Beans'), findsOneWidget);
    expect(find.text('3 albums'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Forest Friends'), findsOneWidget);
    expect(find.byType(PixelSpotifyMark), findsOneWidget);
    await _end(tester, backend);
  });

  testWidgets('a failed save says why; A tries again, B returns', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..spotifySaveError = SpotifySaveError.failed
      ..spotifySaveTime = const Duration(milliseconds: 100);
    await _start(tester, backend);
    backend.castFromPhone();
    await tester.pump(const Duration(milliseconds: 50));
    await _press(tester, LogicalKeyboardKey.keyX);
    await tester.pump(const Duration(milliseconds: 50));
    await _press(tester, LogicalKeyboardKey.keyY);
    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text("That didn't work. Try again."), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    backend.spotifySaveError = SpotifySaveError.unavailable;
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('In a series?'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text("Spotify isn't available right now."), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    await _press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Forest Friends'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    await _end(tester, backend);
  });

  testWidgets("what can't be saved has no Save; a cast that ends leaves "
      'nothing played', (tester) async {
    final backend = FakeBackend();
    await _start(tester, backend);
    backend.castFromPhone(
      const SpotifyPlaying(
        uri: 'spotify:artist:x',
        title: 'Some Artist',
        coverUrl: 'https://covers.invalid/x.jpg',
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await _press(tester, LogicalKeyboardKey.keyX);
    await tester.pump(const Duration(milliseconds: 50));
    // The cover doesn't load here: the placeholder, without an error.
    expect(tester.takeException(), isNull);
    expect(find.text('Some Artist'), findsOneWidget);
    expect(find.text('Save'), findsNothing);
    await _press(tester, LogicalKeyboardKey.keyY);
    expect(find.text('Where does it go?'), findsNothing);

    backend.castEnds();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Nothing played yet'), findsOneWidget);
    await _end(tester, backend);
  });
}
