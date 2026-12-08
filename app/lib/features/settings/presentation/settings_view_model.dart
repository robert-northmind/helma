import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/app_router.dart';

/// What a row is about; the screen names it in the current language.
enum SettingsTopic {
  theme,
  language,
  screenSleep,
  parentMode,
  deviceInfo,
  // Parent mode's.
  manageLibrary,
  learning,
  wifi,
  bluetooth,
  maxVolume,
  timer,
  timeZone,
  // Timer's.
  timerLength,
  timerMode,
  timerStart,
  timerStartAgain,
  timerCancel,
  // Max volume's.
  volumeOutput,
  volumeSpeaker,
  volumeHeadphones,
  volumeBluetooth,
  softwareUpdate,
  changePin,
}

class SettingsRow extends Equatable {
  const SettingsRow(this.icon, this.topic, {this.route});
  final IconData icon;
  final SettingsTopic topic;

  /// The screen A opens; null for rows that come later or switch in place.
  final String? route;

  /// The look, the language, the screen timeout, or a row of Max volume:
  /// left/right (or A) switch it in place.
  bool get isChoice => switch (topic) {
    SettingsTopic.theme ||
    SettingsTopic.language ||
    SettingsTopic.screenSleep ||
    SettingsTopic.volumeOutput ||
    SettingsTopic.volumeSpeaker ||
    SettingsTopic.volumeHeadphones ||
    SettingsTopic.volumeBluetooth ||
    SettingsTopic.timerLength ||
    SettingsTopic.timerMode => true,
    _ => false,
  };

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

/// Settings: what kids may change (Theme, Language and Screen timeout
/// switch in place), Parent mode behind its PIN, and Device info.
final settingsViewModelProvider =
    NotifierProvider<SettingsViewModel, SettingsUiState>(SettingsViewModel.new);

class SettingsViewModel extends Notifier<SettingsUiState>
    implements SettingsActions {
  @override
  SettingsUiState build() => const SettingsUiState(
    rows: [
      SettingsRow(Icons.palette_rounded, SettingsTopic.theme),
      SettingsRow(Icons.translate_rounded, SettingsTopic.language),
      SettingsRow(Icons.bedtime_rounded, SettingsTopic.screenSleep),
      SettingsRow(
        Icons.lock_rounded,
        SettingsTopic.parentMode,
        route: Routes.parentMode,
      ),
      SettingsRow(
        Icons.info_outline_rounded,
        SettingsTopic.deviceInfo,
        route: Routes.deviceInfo,
      ),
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

/// Parent mode, once its PIN is entered. Timer first: used most, in the
/// evening.
final parentModeViewModelProvider =
    NotifierProvider<ParentModeViewModel, SettingsUiState>(
      ParentModeViewModel.new,
    );

class ParentModeViewModel extends Notifier<SettingsUiState>
    implements SettingsActions {
  @override
  SettingsUiState build() => const SettingsUiState(
    rows: [
      SettingsRow(
        Icons.timer_rounded,
        SettingsTopic.timer,
        route: Routes.timer,
      ),
      SettingsRow(
        Icons.library_add_rounded,
        SettingsTopic.manageLibrary,
        route: Routes.manageLibrary,
      ),
      SettingsRow(
        Icons.school_rounded,
        SettingsTopic.learning,
        route: Routes.learning,
      ),
      SettingsRow(Icons.wifi_rounded, SettingsTopic.wifi, route: Routes.wifi),
      SettingsRow(
        Icons.bluetooth_rounded,
        SettingsTopic.bluetooth,
        route: Routes.bluetooth,
      ),
      SettingsRow(
        Icons.volume_up_rounded,
        SettingsTopic.maxVolume,
        route: Routes.maxVolume,
      ),
      SettingsRow(
        Icons.schedule_rounded,
        SettingsTopic.timeZone,
        route: Routes.timeZone,
      ),
      SettingsRow(
        Icons.system_update_rounded,
        SettingsTopic.softwareUpdate,
        route: Routes.update,
      ),
      SettingsRow(
        Icons.password_rounded,
        SettingsTopic.changePin,
        route: Routes.changePin,
      ),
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
