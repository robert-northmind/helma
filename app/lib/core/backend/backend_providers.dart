import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fake_backend.dart';
import 'models.dart';
import 'player_backend.dart';
import 'service_backend.dart';

/// `--dart-define=GPI_BACKEND=fake|service`; default: the service on Linux
/// (the device), the fake elsewhere (the Mac). Tests override the provider.
const _backendChoice = String.fromEnvironment('GPI_BACKEND');

final playerBackendProvider = Provider<PlayerBackend>((ref) {
  final useService = _backendChoice.isEmpty
      ? Platform.isLinux
      : _backendChoice == 'service';
  final backend = useService ? ServiceBackend() : FakeBackend();
  ref.onDispose(backend.dispose);
  return backend;
});

/// Current playback, updated only when the backend reports a change.
final playerStateProvider = NotifierProvider<PlayerStateNotifier, PlayerState>(
  PlayerStateNotifier.new,
);

class PlayerStateNotifier extends Notifier<PlayerState> {
  @override
  PlayerState build() {
    final source = ref.watch(playerBackendProvider).state;
    void update() => state = source.value;
    source.addListener(update);
    ref.onDispose(() => source.removeListener(update));
    return source.value;
  }
}

/// False while the screen sleeps (set by the device service).
final screenOnProvider = NotifierProvider<ScreenOnNotifier, bool>(
  ScreenOnNotifier.new,
);

class ScreenOnNotifier extends Notifier<bool> {
  @override
  bool build() {
    final source = ref.watch(playerBackendProvider).screenOn;
    void update() => state = source.value;
    source.addListener(update);
    ref.onDispose(() => source.removeListener(update));
    return source.value;
  }
}

/// Wi-Fi and clock for the status bar.
final deviceStatusProvider =
    NotifierProvider<DeviceStatusNotifier, DeviceStatus>(
      DeviceStatusNotifier.new,
    );

class DeviceStatusNotifier extends Notifier<DeviceStatus> {
  @override
  DeviceStatus build() {
    final source = ref.watch(playerBackendProvider).status;
    void update() => state = source.value;
    source.addListener(update);
    ref.onDispose(() => source.removeListener(update));
    return source.value;
  }
}

/// The library of covers and series; loaded while the splash shows. Reloaded when the
/// service reports a change, and when the loaded item changes, so the item
/// left behind shows its new resume point (the loaded item itself is shown
/// from the live player state).
final libraryProvider = FutureProvider<Library>((ref) {
  final backend = ref.watch(playerBackendProvider);
  ref.listen(
    playerStateProvider.select((s) => s.itemId),
    (_, _) => ref.invalidateSelf(),
  );
  final changes = backend.libraryChanges.listen((_) => ref.invalidateSelf());
  ref.onDispose(changes.cancel);
  return backend.library();
});

/// The item currently loaded in the player, if it is in the library.
final loadedItemProvider = Provider<LibraryItem?>((ref) {
  final id = ref.watch(playerStateProvider.select((s) => s.itemId));
  final items = ref.watch(libraryProvider).value?.items ?? const [];
  return items.where((i) => i.id == id).firstOrNull;
});
