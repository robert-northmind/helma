import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/app_router.dart';

class SettingsRow extends Equatable {
  const SettingsRow(this.icon, this.label, {this.route, this.isTheme = false});
  final IconData icon;
  final String label;

  /// The screen A opens; null for rows that come later.
  final String? route;

  /// The look: left/right (or A) switch it in place.
  final bool isTheme;

  @override
  List<Object?> get props => [icon, label, route, isTheme];
}

class SettingsUiState extends Equatable {
  const SettingsUiState({required this.rows, required this.selected});
  final List<SettingsRow> rows;
  final int selected;

  SettingsRow get selectedRow => rows[selected];

  @override
  List<Object?> get props => [rows, selected];
}

abstract interface class SettingsActions {
  void moveSelection(int delta);
}

/// Manage library opens its screen and Theme switches the look; the other
/// rows are placeholders until stage 4
/// (Wi-Fi, Bluetooth, updates, parent mode).
final settingsViewModelProvider =
    NotifierProvider<SettingsViewModel, SettingsUiState>(SettingsViewModel.new);

class SettingsViewModel extends Notifier<SettingsUiState>
    implements SettingsActions {
  @override
  SettingsUiState build() => const SettingsUiState(
    rows: [
      SettingsRow(
        Icons.library_add_rounded,
        'Manage library',
        route: Routes.manageLibrary,
      ),
      SettingsRow(Icons.palette_rounded, 'Theme', isTheme: true),
      SettingsRow(Icons.wifi_rounded, 'Wi-Fi'),
      SettingsRow(Icons.bluetooth_rounded, 'Bluetooth'),
      SettingsRow(Icons.system_update_rounded, 'Software update'),
      SettingsRow(Icons.lock_rounded, 'Parent mode'),
    ],
    selected: 0,
  );

  @override
  void moveSelection(int delta) {
    state = SettingsUiState(
      rows: state.rows,
      selected: (state.selected + delta).clamp(0, state.rows.length - 1),
    );
  }
}
