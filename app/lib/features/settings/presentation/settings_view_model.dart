import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/app_router.dart';

/// What a row is about; the screen names it in the current language.
enum SettingsTopic {
  manageLibrary,
  theme,
  language,
  wifi,
  bluetooth,
  softwareUpdate,
  parentMode,
}

class SettingsRow extends Equatable {
  const SettingsRow(this.icon, this.topic, {this.route});
  final IconData icon;
  final SettingsTopic topic;

  /// The screen A opens; null for rows that come later or switch in place.
  final String? route;

  /// The look or the language: left/right (or A) switch it in place.
  bool get isChoice =>
      topic == SettingsTopic.theme || topic == SettingsTopic.language;

  @override
  List<Object?> get props => [icon, topic, route];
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

/// Manage library opens its screen, Theme switches the look and Language
/// the language; the other rows are placeholders until stage 4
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
        SettingsTopic.manageLibrary,
        route: Routes.manageLibrary,
      ),
      SettingsRow(Icons.palette_rounded, SettingsTopic.theme),
      SettingsRow(Icons.translate_rounded, SettingsTopic.language),
      SettingsRow(Icons.wifi_rounded, SettingsTopic.wifi),
      SettingsRow(Icons.bluetooth_rounded, SettingsTopic.bluetooth),
      SettingsRow(Icons.system_update_rounded, SettingsTopic.softwareUpdate),
      SettingsRow(Icons.lock_rounded, SettingsTopic.parentMode),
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
