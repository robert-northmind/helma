import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SettingsRow extends Equatable {
  const SettingsRow(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  List<Object?> get props => [icon, label];
}

class SettingsUiState extends Equatable {
  const SettingsUiState({required this.rows, required this.selected});
  final List<SettingsRow> rows;
  final int selected;

  @override
  List<Object?> get props => [rows, selected];
}

abstract interface class SettingsActions {
  void moveSelection(int delta);
}

/// Placeholder rows until stage 4 (Wi-Fi, Bluetooth, updates, parent mode).
final settingsViewModelProvider =
    NotifierProvider<SettingsViewModel, SettingsUiState>(SettingsViewModel.new);

class SettingsViewModel extends Notifier<SettingsUiState>
    implements SettingsActions {
  @override
  SettingsUiState build() => const SettingsUiState(
    rows: [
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
