import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/features/now_playing/domain/skip_controller.dart';
import 'package:gpi_player/features/now_playing/presentation/now_playing_view_model.dart';

void main() {
  // testWidgets for its fake clock: hold timing is driven by tester.pump.
  testWidgets('tap skips, hold seeks faster the longer it is held', (
    tester,
  ) async {
    final backend = FakeBackend(latency: Duration.zero);
    final container = ProviderContainer(
      overrides: [playerBackendProvider.overrideWithValue(backend)],
    );
    addTearDown(container.dispose);
    final sub = container.listen(nowPlayingViewModelProvider(null), (_, _) {});
    final vm = container.read(nowPlayingViewModelProvider(null).notifier);
    // The fake's calls finish on zero-length timers; pump() alone won't run them.
    Future<void> settle() => tester.pump(const Duration(milliseconds: 1));
    // Fake time: start the calls, then pump instead of awaiting them.
    backend.play('fox');
    await settle();
    backend.togglePause(); // paused: position only moves by seeking
    await settle();

    vm.skipPressed(1);
    await tester.pump(const Duration(milliseconds: 100));
    vm.skipReleased(1);
    await settle();
    expect(sub.read().player.trackIndex, 1, reason: 'a tap skips');

    vm.skipPressed(1);
    await tester.pump(SkipController.holdAfter);
    await settle();
    expect(sub.read().player.position, const Duration(seconds: 5));
    // 7 more steps of 5 s, then 15 s steps.
    for (var i = 0; i < 8; i++) {
      await tester.pump(SkipController.seekEvery);
    }
    await settle();
    expect(sub.read().player.position, const Duration(seconds: 55));
    vm.skipReleased(1);
    await tester.pump(const Duration(seconds: 1));
    expect(sub.read().player.trackIndex, 1, reason: 'a hold does not skip');
    expect(sub.read().player.position, const Duration(seconds: 55));

    vm.skipPressed(-1);
    await tester.pump(SkipController.holdAfter);
    vm.skipReleased(-1);
    await settle();
    expect(sub.read().player.position, const Duration(seconds: 50));
  });

  testWidgets('what a phone started from Spotify shows like an item', (
    tester,
  ) async {
    final backend = FakeBackend(latency: Duration.zero);
    final container = ProviderContainer(
      overrides: [playerBackendProvider.overrideWithValue(backend)],
    );
    addTearDown(container.dispose);
    Future<void> settle() => tester.pump(const Duration(milliseconds: 1));
    container.listen(libraryProvider, (_, _) {});
    final sub = container.listen(nowPlayingViewModelProvider(null), (_, _) {});
    final vm = container.read(nowPlayingViewModelProvider(null).notifier);
    await settle();
    expect(sub.read().item, isNull, reason: 'nothing played yet');
    expect(sub.read().canSave, isFalse);

    backend.castFromPhone(
      const SpotifyPlaying(
        uri: 'spotify:album:x',
        title: 'Forest Friends',
        saveable: true,
        artist: 'The Acorns',
        coverUrl: 'https://covers.invalid/x.jpg',
      ),
    );
    await settle();
    await settle();
    final ui = sub.read();
    expect(ui.player.itemId, isNull);
    expect(ui.isPreview, isFalse);
    expect(ui.item?.title, 'Forest Friends');
    expect(ui.item?.source, ItemSource.spotify);
    expect(ui.item?.coverUrl, 'https://covers.invalid/x.jpg');
    expect(ui.cast?.artist, 'The Acorns');
    expect(ui.canSave, isTrue);
    expect(ui.player.trackTitle, 'Song 1');

    // The normal controls.
    vm.playOrToggle();
    await settle();
    expect(sub.read().player.playing, isFalse);
    vm.skipPressed(1);
    await tester.pump(const Duration(milliseconds: 100));
    vm.skipReleased(1);
    await settle();
    await settle();
    expect(sub.read().player.trackTitle, 'Song 2');
    expect(sub.read().cast?.trackTitle, 'Song 2');

    // A saved item takes over: the cast is gone.
    backend.play('fox');
    await settle();
    await settle();
    expect(sub.read().item?.id, 'fox');
    expect(sub.read().cast, isNull);
    backend.togglePause();
    await settle();
  });

  testWidgets('a cover opened from the library is a preview until A', (
    tester,
  ) async {
    final backend = FakeBackend(latency: Duration.zero);
    final container = ProviderContainer(
      overrides: [playerBackendProvider.overrideWithValue(backend)],
    );
    addTearDown(container.dispose);
    Future<void> settle() => tester.pump(const Duration(milliseconds: 1));
    container.listen(libraryProvider, (_, _) {});
    backend.play('songs');
    await settle();

    final sub = container.listen(nowPlayingViewModelProvider('fox'), (_, _) {});
    final vm = container.read(nowPlayingViewModelProvider('fox').notifier);
    await settle();
    expect(sub.read().isPreview, isTrue);
    expect(sub.read().item?.id, 'fox');
    expect(sub.read().item?.startsFromBeginning, isTrue);

    vm.skipPressed(1); // ignored in a preview
    vm.skipReleased(1);
    await settle();
    expect(backend.state.value.itemId, 'songs');
    expect(backend.state.value.playing, isTrue, reason: 'music keeps playing');

    vm.playOrToggle();
    await settle();
    expect(sub.read().isPreview, isFalse);
    expect(backend.state.value.itemId, 'fox');
    expect(backend.state.value.playing, isTrue);
    vm.playOrToggle(); // now a normal page: pauses
    await settle();
    expect(backend.state.value.playing, isFalse);
  });
}
