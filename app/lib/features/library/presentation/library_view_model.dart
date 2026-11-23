import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';

class LibraryUiState extends Equatable {
  const LibraryUiState({
    required this.items,
    required this.selected,
    required this.player,
  });

  final List<LibraryItem> items;
  final int selected;
  final PlayerState player;

  LibraryItem? get selectedItem => items.isEmpty ? null : items[selected];

  /// The selected cover is the one loaded in the player.
  bool get selectedIsLoaded =>
      selectedItem != null && player.itemId == selectedItem!.id;

  @override
  List<Object?> get props => [items, selected, player];
}

abstract interface class LibraryActions {
  void moveSelection(int delta);

  /// Plays (or resumes) the selected cover.
  void playSelected();
  void togglePause();
}

/// Selected cover, kept while moving between screens.
final _selectionProvider = NotifierProvider<_Selection, int>(_Selection.new);

class _Selection extends Notifier<int> {
  @override
  int build() => 0;
  void set(int value) => state = value;
}

final libraryViewModelProvider =
    NotifierProvider<LibraryViewModel, LibraryUiState>(LibraryViewModel.new);

class LibraryViewModel extends Notifier<LibraryUiState>
    implements LibraryActions {
  @override
  LibraryUiState build() {
    final items = ref.watch(libraryProvider).value ?? const [];
    final selected = ref.watch(_selectionProvider);
    return LibraryUiState(
      items: items,
      selected: items.isEmpty ? 0 : selected.clamp(0, items.length - 1),
      player: ref.watch(playerStateProvider),
    );
  }

  @override
  void moveSelection(int delta) {
    final n = state.items.length;
    if (n == 0) return;
    ref.read(_selectionProvider.notifier).set((state.selected + delta) % n);
  }

  @override
  void playSelected() {
    final item = state.selectedItem;
    if (item != null) ref.read(playerBackendProvider).play(item.id);
  }

  @override
  void togglePause() => ref.read(playerBackendProvider).togglePause();
}
