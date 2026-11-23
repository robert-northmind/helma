import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/features/library/presentation/library_view_model.dart';

void main() {
  test('selection wraps and the loaded cover is marked', () async {
    final backend = FakeBackend(latency: Duration.zero);
    final container = ProviderContainer(
      overrides: [playerBackendProvider.overrideWithValue(backend)],
    );
    addTearDown(container.dispose);
    final sub = container.listen(libraryViewModelProvider, (_, _) {});
    await container.read(libraryProvider.future);
    final vm = container.read(libraryViewModelProvider.notifier);

    expect(sub.read().selected, 0);
    vm.moveSelection(-1);
    expect(sub.read().selected, sub.read().items.length - 1);
    vm.moveSelection(2);
    expect(sub.read().selected, 1);

    await backend.play(sub.read().selectedItem!.id);
    await pumpEventQueue();
    expect(sub.read().selectedIsLoaded, isTrue);
    expect(sub.read().player.playing, isTrue);
    vm.togglePause();
    await pumpEventQueue();
    expect(sub.read().player.playing, isFalse);
  });
}
