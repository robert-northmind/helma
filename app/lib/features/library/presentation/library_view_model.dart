import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';
import '../domain/shelf.dart';

/// Which covers a library screen shows: the top of a kind's shelf, or the
/// episodes of one of its series.
typedef Shelf = ({ItemKind kind, String? series});

class LibraryUiState extends Equatable {
  const LibraryUiState({
    required this.shelf,
    required this.entries,
    required this.selected,
    required this.player,
  });

  final Shelf shelf;
  final List<ShelfEntry> entries;
  final int selected;
  final PlayerState player;

  ShelfEntry? get selectedEntry => entries.isEmpty ? null : entries[selected];

  /// The selected cover is the one loaded in the player, or the series it
  /// is in.
  bool get selectedIsLoaded => switch (selectedEntry) {
    ItemEntry(:final item) => item.id == player.itemId,
    SeriesEntry(:final episodes) => episodes.any((e) => e.id == player.itemId),
    null => false,
  };

  @override
  List<Object?> get props => [shelf, entries, selected, player];
}

abstract interface class LibraryActions {
  void moveSelection(int delta);

  void togglePause();
}

/// The selected cover of a shelf, by [ShelfEntry.key] so it stays on its
/// cover when the order changes; null until the first move. The top of a
/// shelf keeps it while moving between screens; a series forgets it when
/// its screen closes, so it opens on the latest episode again.
final _selectionProvider = NotifierProvider.autoDispose
    .family<_Selection, String?, Shelf>(_Selection.new);

class _Selection extends Notifier<String?> {
  _Selection(this.shelf);

  final Shelf shelf;

  @override
  String? build() {
    if (shelf.series == null) ref.keepAlive();
    return null;
  }

  void set(String key) => state = key;
}

final libraryViewModelProvider = NotifierProvider.autoDispose
    .family<LibraryViewModel, LibraryUiState, Shelf>(LibraryViewModel.new);

class LibraryViewModel extends Notifier<LibraryUiState>
    implements LibraryActions {
  LibraryViewModel(this.shelf);

  final Shelf shelf;

  @override
  LibraryUiState build() {
    final library = ref.watch(libraryProvider).value ?? const Library();
    final player = ref.watch(playerStateProvider);
    final key = ref.watch(_selectionProvider(shelf));
    final series = shelf.series;

    final List<ShelfEntry> entries;
    String? first; // the cover a shelf opens on
    if (series == null) {
      entries = shelfOf(library, shelf.kind, loadedId: player.itemId);
    } else {
      final episodes = episodesOf(library, shelf.kind, series);
      entries = [for (final e in episodes) ItemEntry(e)];
      final latest = latestOf(episodes, loadedId: player.itemId);
      if (latest != null) first = ItemEntry(latest).key;
    }
    var selected = entries.indexWhere((e) => e.key == (key ?? first));
    if (selected < 0) {
      // The selected cover is gone (deleted, or moved to a series): stay
      // near where it was.
      final was = stateOrNull?.selected ?? 0;
      selected = entries.isEmpty ? 0 : was.clamp(0, entries.length - 1);
    }
    return LibraryUiState(
      shelf: shelf,
      entries: entries,
      selected: selected,
      player: player,
    );
  }

  @override
  void moveSelection(int delta) {
    final n = state.entries.length;
    if (n == 0) return;
    final next = state.entries[(state.selected + delta) % n];
    ref.read(_selectionProvider(shelf).notifier).set(next.key);
  }

  @override
  void togglePause() => ref.read(playerBackendProvider).togglePause();
}
