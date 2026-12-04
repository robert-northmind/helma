import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../telemetry/faro_setup.dart';
import 'fake_backend.dart';
import 'models.dart';
import 'player_backend.dart';
import 'service_backend.dart';

/// `--dart-define=GPI_BACKEND=fake|service`; default: the service on Linux
/// (the device), the fake elsewhere (the Mac). Tests override the provider.
const _backendChoice = String.fromEnvironment('GPI_BACKEND');

/// `--dart-define=GPI_SERVICE_URL=http://127.0.0.1:8766`: another address
/// for the service, e.g. a dev server on the Mac when 8765 is taken.
const _serviceUrl = String.fromEnvironment('GPI_SERVICE_URL');

/// `--dart-define=GPI_FAKE_CAST=true`: the fake starts as if a phone had
/// started an album from Spotify on the device, to try saving it.
const _fakeCast = bool.fromEnvironment('GPI_FAKE_CAST');

/// `--dart-define=GPI_FAKE_FAST_TIMER=true`: the fake's listening timer
/// counts seconds instead of minutes, to try it.
const _fakeFastTimer = bool.fromEnvironment('GPI_FAKE_FAST_TIMER');

final playerBackendProvider = Provider<PlayerBackend>((ref) {
  final useService = _backendChoice.isEmpty
      ? Platform.isLinux
      : _backendChoice == 'service';
  final backend = useService
      ? ServiceBackend(
          base: _serviceUrl.isEmpty ? null : Uri.parse(_serviceUrl),
        )
      : FakeBackend(
          settingsFile: _fakeSettingsFile(),
          spotifyStart: const Duration(milliseconds: 1500),
        );
  if (backend is FakeBackend && _fakeCast) backend.castFromPhone();
  if (backend is FakeBackend && _fakeFastTimer) {
    backend.timerMinute = const Duration(seconds: 1);
  }
  ref.onDispose(backend.dispose);
  return backend;
});

/// Where the fake keeps the look and language between launches on the Mac
/// (inside the app's container when sandboxed); null without a home.
File? _fakeSettingsFile() {
  final home = Platform.environment['HOME'];
  if (home == null) return null;
  return File('$home/Library/Application Support/gpi_player/settings.json');
}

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

/// Wi-Fi, clock and where the sound goes, for the status bar.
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

/// The listening timer, as the device service last said.
final listenTimerProvider = NotifierProvider<ListenTimerNotifier, ListenTimer>(
  ListenTimerNotifier.new,
);

class ListenTimerNotifier extends Notifier<ListenTimer> {
  @override
  ListenTimer build() {
    final source = ref.watch(playerBackendProvider).timer;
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

/// The last Spotify item that didn't start, for [PlayNotice]; null: none
/// to show.
final playFailureProvider = NotifierProvider<PlayFailureNotifier, PlayFailure?>(
  PlayFailureNotifier.new,
);

class PlayFailureNotifier extends Notifier<PlayFailure?> {
  /// How long the notice stays.
  static const shownFor = Duration(seconds: 4);
  Timer? _timer;

  @override
  PlayFailure? build() {
    final failures = ref.watch(playerBackendProvider).playFailures.listen((f) {
      state = f;
      pushPlayFailure(f);
      _timer?.cancel();
      _timer = Timer(shownFor, () => state = null);
    });
    ref.onDispose(() {
      failures.cancel();
      _timer?.cancel();
    });
    return null;
  }
}

/// Spotify on the device: whether it can play and what it has loaded.
/// Read again whenever the service says it changed. A backend that can't
/// answer counts as no Spotify.
final spotifyProvider = FutureProvider<SpotifyInfo>((ref) async {
  final backend = ref.watch(playerBackendProvider);
  final changes = backend.spotifyChanges.listen((_) => ref.invalidateSelf());
  ref.onDispose(changes.cancel);
  try {
    return await backend.spotify();
  } on Object {
    return const SpotifyInfo();
  }
});

/// The item currently loaded in the player, if it is in the library.
final loadedItemProvider = Provider<LibraryItem?>((ref) {
  final id = ref.watch(playerStateProvider.select((s) => s.itemId));
  final items = ref.watch(libraryProvider).value?.items ?? const [];
  return items.where((i) => i.id == id).firstOrNull;
});
