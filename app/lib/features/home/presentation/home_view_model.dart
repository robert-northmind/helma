import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/helma_style.dart';

class HomeTile extends Equatable {
  const HomeTile(this.label, this.kind, this.route);
  final String label;

  /// Which icon the look draws.
  final HomeTileKind kind;
  final String route;

  @override
  List<Object?> get props => [label, kind, route];
}

class HomeUiState extends Equatable {
  const HomeUiState({required this.tiles, required this.selected});
  final List<HomeTile> tiles;
  final int selected;

  HomeTile get selectedTile => tiles[selected];

  @override
  List<Object?> get props => [tiles, selected];
}

abstract interface class HomeActions {
  void moveSelection(int delta);
}

final homeViewModelProvider = NotifierProvider<HomeViewModel, HomeUiState>(
  HomeViewModel.new,
);

class HomeViewModel extends Notifier<HomeUiState> implements HomeActions {
  @override
  HomeUiState build() => const HomeUiState(
    tiles: [
      HomeTile('Stories', HomeTileKind.stories, Routes.stories),
      HomeTile('Music', HomeTileKind.music, Routes.music),
      HomeTile('Settings', HomeTileKind.settings, Routes.settings),
    ],
    selected: 0,
  );

  @override
  void moveSelection(int delta) {
    final n = state.tiles.length;
    state = HomeUiState(
      tiles: state.tiles,
      selected: (state.selected + delta) % n,
    );
  }
}
