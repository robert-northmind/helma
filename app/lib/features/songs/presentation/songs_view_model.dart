import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';

/// An item's tracks, read again when the library changes.
final tracksProvider = FutureProvider.autoDispose.family<List<Track>, String>((
  ref,
  itemId,
) {
  ref.watch(libraryProvider.select((l) => l.value?.items));
  return ref.watch(playerBackendProvider).tracks(itemId);
});

class SongsUiState extends Equatable {
  const SongsUiState({
    required this.item,
    required this.songs,
    required this.selected,
    required this.player,
  });

  /// Null until the library has it (or once it is gone).
  final LibraryItem? item;

  final AsyncValue<List<Track>> songs;
  final int selected;
  final PlayerState player;

  /// The song in the player, if it is one of these.
  int? get loadedSong =>
      item != null && player.itemId == item!.id ? player.trackIndex : null;

  @override
  List<Object?> get props => [item, songs, selected, player];
}

abstract interface class SongsActions {
  /// Up/down; stops at the ends.
  void moveSelection(int delta);

  /// Plays the selected song from its start; the song already in the
  /// player only resumes. Completes when the player reports it (or after a
  /// while), so its page opens already playing.
  Future<void> playSelected();

  void togglePause();
}

final songsViewModelProvider = NotifierProvider.autoDispose
    .family<SongsViewModel, SongsUiState, String>(SongsViewModel.new);

class SongsViewModel extends Notifier<SongsUiState> implements SongsActions {
  SongsViewModel(this.itemId);

  final String itemId;

  /// Set by the first move; until then the list opens on the song in the
  /// player, else where the album would continue.
  int? _picked;

  @override
  SongsUiState build() {
    final items = ref.watch(libraryProvider).value?.items ?? const [];
    final item = items.where((i) => i.id == itemId).firstOrNull;
    final songs = ref.watch(tracksProvider(itemId));
    final player = ref.watch(playerStateProvider);
    final count = songs.value?.length ?? 0;
    final start = player.itemId == itemId
        ? player.trackIndex
        : item?.resumeTrack ?? 0;
    final selected = count == 0 ? 0 : (_picked ?? start).clamp(0, count - 1);
    return SongsUiState(
      item: item,
      songs: songs,
      selected: selected,
      player: player,
    );
  }

  @override
  void moveSelection(int delta) {
    final count = state.songs.value?.length ?? 0;
    if (count == 0) return;
    _picked = (state.selected + delta).clamp(0, count - 1);
    if (_picked != state.selected) {
      state = SongsUiState(
        item: state.item,
        songs: state.songs,
        selected: _picked!,
        player: state.player,
      );
    }
  }

  @override
  Future<void> playSelected() async {
    if ((state.songs.value?.length ?? 0) == 0) return;
    final track = state.selected;
    final again = state.loadedSong == track;
    final backend = ref.read(playerBackendProvider);
    bool there() {
      final s = backend.state.value;
      return s.itemId == itemId && s.trackIndex == track && s.playing;
    }

    final reported = Completer<void>();
    void check() {
      if (there() && !reported.isCompleted) reported.complete();
    }

    backend.state.addListener(check);
    try {
      await backend.play(itemId, track: again ? null : track);
      check();
      await reported.future.timeout(
        const Duration(seconds: 1),
        onTimeout: () {},
      );
    } finally {
      backend.state.removeListener(check);
    }
  }

  @override
  void togglePause() => ref.read(playerBackendProvider).togglePause();
}
