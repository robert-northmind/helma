import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';
import '../domain/skip_controller.dart';

class NowPlayingUiState extends Equatable {
  const NowPlayingUiState({required this.item, required this.player});

  /// Null until something has been played (or cued) since boot.
  final LibraryItem? item;
  final PlayerState player;

  @override
  List<Object?> get props => [item, player];
}

abstract interface class NowPlayingActions {
  void togglePause();

  /// Left (-1) or right (+1) went down: a tap skips, a hold seeks.
  void skipPressed(int direction);
  void skipReleased(int direction);
}

final nowPlayingViewModelProvider =
    NotifierProvider.autoDispose<NowPlayingViewModel, NowPlayingUiState>(
      NowPlayingViewModel.new,
    );

class NowPlayingViewModel extends Notifier<NowPlayingUiState>
    implements NowPlayingActions {
  late SkipController _skip;

  @override
  NowPlayingUiState build() {
    _skip = ref.watch(skipControllerProvider);
    return NowPlayingUiState(
      item: ref.watch(loadedItemProvider),
      player: ref.watch(playerStateProvider),
    );
  }

  @override
  void togglePause() => ref.read(playerBackendProvider).togglePause();

  @override
  void skipPressed(int direction) => _skip.pressed(direction);

  @override
  void skipReleased(int direction) => _skip.released(direction);
}
