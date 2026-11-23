import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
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
    final sub = container.listen(nowPlayingViewModelProvider, (_, _) {});
    final vm = container.read(nowPlayingViewModelProvider.notifier);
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
}
