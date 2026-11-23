import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/app_router.dart';

class HomeTile extends Equatable {
  const HomeTile(this.label, this.icon, this.route);
  final String label;
  final IconData icon;
  final String route;

  @override
  List<Object?> get props => [label, icon, route];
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
      HomeTile('Music', Icons.library_music_rounded, Routes.library),
      HomeTile('Settings', Icons.settings_rounded, Routes.settings),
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
