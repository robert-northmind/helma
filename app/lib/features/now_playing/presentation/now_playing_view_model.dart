import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';
import '../domain/skip_controller.dart';

class NowPlayingUiState extends Equatable {
  const NowPlayingUiState({
    required this.item,
    required this.player,
    required this.isPreview,
    this.cast,
    this.waiting = false,
  });

  /// The item shown; null if nothing has been played (or cued) since boot.
  /// For a [cast], made up from what Spotify says of it.
  final LibraryItem? item;
  final PlayerState player;

  /// Spotify plays something a phone started on the device that isn't on a
  /// shelf: [item] stands in for it.
  final SpotifyPlaying? cast;

  /// Something plays, and what it is hasn't been read yet: show nothing
  /// rather than "nothing played yet".
  final bool waiting;

  /// Y can put the [cast] on a shelf.
  bool get canSave =>
      player.itemId == null &&
      (cast?.saveable ?? false) &&
      cast?.itemId == null;

  /// [item] was opened from the library but isn't the one in the player:
  /// show where it would start; whatever is playing keeps playing.
  final bool isPreview;

  @override
  List<Object?> get props => [item, player, isPreview, cast, waiting];
}

abstract interface class NowPlayingActions {
  /// A / Start: plays a previewed item, otherwise play/pause.
  void playOrToggle();

  /// Left (-1) or right (+1) went down: a tap skips, a hold seeks.
  void skipPressed(int direction);
  void skipReleased(int direction);
}

/// Argument: the item opened from the library, or null for whatever is
/// loaded in the player (X button).
final nowPlayingViewModelProvider = NotifierProvider.autoDispose
    .family<NowPlayingViewModel, NowPlayingUiState, String?>(
      NowPlayingViewModel.new,
    );

class NowPlayingViewModel extends Notifier<NowPlayingUiState>
    implements NowPlayingActions {
  NowPlayingViewModel(this.itemId);

  final String? itemId;
  late SkipController _skip;

  @override
  NowPlayingUiState build() {
    _skip = ref.watch(skipControllerProvider);
    final player = ref.watch(playerStateProvider);
    final loaded = ref.watch(loadedItemProvider);
    if (itemId == null || itemId == player.itemId) {
      if (loaded != null || itemId != null) {
        return NowPlayingUiState(
          item: loaded,
          player: player,
          isPreview: false,
        );
      }
      // Nothing from the library: Spotify may play what a phone started.
      // Just saved, it is an item the library hasn't listed yet: it stays
      // on screen meanwhile.
      final spotify = ref.watch(spotifyProvider);
      final cast = spotify.value?.playing;
      return NowPlayingUiState(
        item: cast == null
            ? null
            : LibraryItem(
                id: '',
                title: cast.title,
                kind: cast.kind,
                trackCount: 0,
                source: ItemSource.spotify,
                coverUrl: cast.coverUrl,
                color: 0xff3d7a5c,
              ),
        player: player,
        isPreview: false,
        cast: cast,
        waiting:
            cast == null &&
            spotify.isLoading &&
            (player.playing || player.duration > Duration.zero),
      );
    }
    final items = ref.watch(libraryProvider).value?.items ?? const [];
    return NowPlayingUiState(
      item: items.where((i) => i.id == itemId).firstOrNull,
      player: player,
      isPreview: true,
    );
  }

  @override
  void playOrToggle() {
    final backend = ref.read(playerBackendProvider);
    final item = state.item;
    if (state.isPreview && item != null) {
      backend.play(item.id);
    } else {
      backend.togglePause();
    }
  }

  @override
  void skipPressed(int direction) {
    if (!state.isPreview) _skip.pressed(direction);
  }

  @override
  void skipReleased(int direction) {
    if (!state.isPreview) _skip.released(direction);
  }
}
