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
  });

  /// The item shown; null if nothing has been played (or cued) since boot.
  final LibraryItem? item;
  final PlayerState player;

  /// [item] was opened from the library but isn't the one in the player:
  /// show where it would start; whatever is playing keeps playing.
  final bool isPreview;

  @override
  List<Object?> get props => [item, player, isPreview];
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
      return NowPlayingUiState(item: loaded, player: player, isPreview: false);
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
