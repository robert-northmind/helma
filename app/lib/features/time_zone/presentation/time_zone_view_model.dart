import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';

class TimeZoneUiState extends Equatable {
  const TimeZoneUiState({
    this.zones = const [],
    this.selected = 0,
    this.loaded = false,
    this.failed = false,
    this.saving = false,
  });

  /// West to east.
  final List<TimeZoneChoice> zones;
  final int selected;

  /// The service answered.
  final bool loaded;

  /// It didn't, or the choice wasn't stored.
  final bool failed;
  final bool saving;

  TimeZoneChoice? get selectedZone => zones.isEmpty ? null : zones[selected];

  TimeZoneUiState copyWith({int? selected, bool? failed, bool? saving}) =>
      TimeZoneUiState(
        zones: zones,
        selected: selected ?? this.selected,
        loaded: loaded,
        failed: failed ?? this.failed,
        saving: saving ?? this.saving,
      );

  @override
  List<Object?> get props => [zones, selected, loaded, failed, saving];
}

abstract interface class TimeZoneActions {
  /// Up/down by one, left/right by a screenful; past an end it goes on
  /// from the other.
  void moveSelection(int delta);

  /// A: the clock shows the selected zone's time. True once stored.
  Future<bool> confirm();
}

final timeZoneViewModelProvider =
    NotifierProvider.autoDispose<TimeZoneViewModel, TimeZoneUiState>(
      TimeZoneViewModel.new,
    );

/// The cities to pick the clock's time zone from, starting on the one
/// picked before, else on the service's guess.
class TimeZoneViewModel extends Notifier<TimeZoneUiState>
    implements TimeZoneActions {
  @override
  TimeZoneUiState build() {
    _load();
    return const TimeZoneUiState();
  }

  Future<void> _load() async {
    try {
      final info = await ref.read(playerBackendProvider).timeZone();
      if (!ref.mounted) return;
      final at = info.zones.indexWhere(
        (z) => z.id == (info.zone ?? info.guess),
      );
      state = TimeZoneUiState(
        zones: info.zones,
        selected: at < 0 ? 0 : at,
        loaded: true,
        failed: info.zones.isEmpty,
      );
    } on Object catch (e) {
      debugPrint('time zones: $e');
      if (ref.mounted) {
        state = const TimeZoneUiState(loaded: true, failed: true);
      }
    }
  }

  @override
  void moveSelection(int delta) {
    if (state.zones.isEmpty || state.saving) return;
    state = state.copyWith(
      // Round the world: the far west is one step from the far east.
      selected: (state.selected + delta) % state.zones.length,
      failed: false,
    );
  }

  @override
  Future<bool> confirm() async {
    final zone = state.selectedZone;
    if (zone == null || state.saving) return false;
    state = state.copyWith(saving: true, failed: false);
    try {
      await ref.read(playerBackendProvider).setTimeZone(zone.id);
    } on Object catch (e) {
      debugPrint('time zone ${zone.id}: not saved: $e');
      if (ref.mounted) state = state.copyWith(saving: false, failed: true);
      return false;
    }
    if (ref.mounted) state = state.copyWith(saving: false);
    return true;
  }
}
