import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';

/// Wi-Fi as the service reports it; asked again when it says Wi-Fi
/// changed. Parent mode's Wi-Fi row shows it too.
final wifiInfoProvider = FutureProvider.autoDispose<WifiInfo>((ref) {
  final backend = ref.watch(playerBackendProvider);
  final changes = backend.wifiChanges.listen((_) => ref.invalidateSelf());
  ref.onDispose(changes.cancel);
  return backend.wifi();
});

/// A selectable row of the Wi-Fi screen.
sealed class WifiRow extends Equatable {
  const WifiRow();
}

/// Wi-Fi on/off.
class WifiSwitchRow extends WifiRow {
  const WifiSwitchRow();
  @override
  List<Object?> get props => const [];
}

class SavedRow extends WifiRow {
  const SavedRow(this.network);
  final SavedNetwork network;
  @override
  List<Object?> get props => [network];
}

class NearbyRow extends WifiRow {
  const NearbyRow(this.network);
  final NearbyNetwork network;
  @override
  List<Object?> get props => [network];
}

/// A short line under the list after a press that did nothing.
enum WifiNote { lastNetwork, enterprise, turnOnFirst, failed }

class WifiUiState extends Equatable {
  const WifiUiState({
    this.info,
    this.selected = 0,
    this.confirmForget,
    this.note,
    this.searching = false,
  });

  /// Null until the service answered.
  final WifiInfo? info;
  final int selected;

  /// Asking whether to forget this one (A yes, B no).
  final SavedNetwork? confirmForget;
  final WifiNote? note;

  /// A search is running.
  final bool searching;

  List<WifiRow> get rows => [
    const WifiSwitchRow(),
    if (info case final info?) ...[
      for (final n in info.saved) SavedRow(n),
      if (info.enabled)
        for (final n in info.nearby) NearbyRow(n),
    ],
  ];

  WifiRow get selectedRow => rows[selected.clamp(0, rows.length - 1)];

  WifiUiState copyWith({
    WifiInfo? info,
    int? selected,
    SavedNetwork? Function()? confirmForget,
    WifiNote? Function()? note,
    bool? searching,
  }) => WifiUiState(
    info: info ?? this.info,
    selected: selected ?? this.selected,
    confirmForget: confirmForget != null ? confirmForget() : this.confirmForget,
    note: note != null ? note() : this.note,
    searching: searching ?? this.searching,
  );

  @override
  List<Object?> get props => [info, selected, confirmForget, note, searching];
}

abstract interface class WifiActions {
  void moveSelection(int delta);

  /// A: switch Wi-Fi, join the selected network, or (asking to forget)
  /// forget it. A network nearby with a password is added from a phone
  /// instead: the screen opens Add network for it.
  Future<void> activate();

  /// Left/right on the switch row.
  Future<void> setEnabled(bool on);

  /// X: ask whether to forget the selected saved network.
  void askForget();

  /// B while asking: keep it. True if there was something to cancel.
  bool cancel();

  /// Y: look for networks again.
  Future<void> search();
}

/// How often the list is read again while the screen shows (signal and
/// networks in range move).
final wifiRefreshProvider = Provider<Duration>(
  (_) => const Duration(seconds: 5),
);

final wifiViewModelProvider =
    NotifierProvider.autoDispose<WifiViewModel, WifiUiState>(WifiViewModel.new);

/// Parent mode → Wi-Fi: on/off, saved networks (A joins, X forgets after
/// asking) and others nearby (A joins an open one). The selection stays on
/// the same network when the list reorders.
class WifiViewModel extends Notifier<WifiUiState> implements WifiActions {
  @override
  WifiUiState build() {
    ref.listen(wifiInfoProvider, (_, next) {
      if (next.value case final info?) _show(info);
    });
    final timer = Timer.periodic(ref.watch(wifiRefreshProvider), (_) {
      if (ref.read(screenOnProvider)) ref.invalidate(wifiInfoProvider);
    });
    ref.onDispose(timer.cancel);
    // Look around once on opening.
    Future.microtask(search);
    return WifiUiState(info: ref.read(wifiInfoProvider).value);
  }

  void _show(WifiInfo info) {
    final keep = state.selectedRow;
    final next = state.copyWith(info: info, searching: false);
    final rows = next.rows;
    var index = rows.indexWhere((r) => _same(r, keep));
    if (index < 0) index = state.selected.clamp(0, rows.length - 1);
    state = next.copyWith(selected: index);
  }

  static bool _same(WifiRow a, WifiRow b) => switch ((a, b)) {
    (WifiSwitchRow(), WifiSwitchRow()) => true,
    (SavedRow(network: final x), SavedRow(network: final y)) => x.id == y.id,
    (NearbyRow(network: final x), NearbyRow(network: final y)) =>
      x.ssid == y.ssid,
    _ => false,
  };

  @override
  void moveSelection(int delta) {
    if (state.confirmForget != null) return;
    state = state.copyWith(
      selected: (state.selected + delta).clamp(0, state.rows.length - 1),
      note: () => null,
    );
  }

  @override
  Future<void> activate() async {
    if (state.confirmForget case final network?) return _forget(network);
    final info = state.info;
    switch (state.selectedRow) {
      case WifiSwitchRow():
        await setEnabled(!(info?.enabled ?? true));
      case SavedRow(:final network) when !network.current:
        await _connect(id: network.id);
      case SavedRow():
        break; // already on it
      case NearbyRow(:final network) when network.enterprise:
        _note(WifiNote.enterprise);
      case NearbyRow(:final network) when network.secure:
        break; // added from a phone: Add network
      case NearbyRow(:final network):
        await _connect(ssid: network.ssid);
    }
  }

  Future<void> _connect({String? id, String? ssid}) async {
    _note(null);
    try {
      final started = await ref
          .read(playerBackendProvider)
          .connectWifi(id: id, ssid: ssid);
      if (!started) _note(WifiNote.turnOnFirst);
    } on Object catch (e) {
      debugPrint('wifi connect: $e');
      _note(WifiNote.failed);
    }
    _reload();
  }

  @override
  Future<void> setEnabled(bool on) async {
    if (state.info?.enabled == on) return;
    _note(null);
    try {
      await ref.read(playerBackendProvider).setWifiEnabled(on);
    } on Object catch (e) {
      debugPrint('wifi on=$on: $e');
      _note(WifiNote.failed);
    }
    _reload();
  }

  @override
  void askForget() {
    if (state.selectedRow case SavedRow(:final network)) {
      if ((state.info?.saved.length ?? 0) <= 1) {
        return _note(WifiNote.lastNetwork);
      }
      state = state.copyWith(confirmForget: () => network, note: () => null);
    }
  }

  @override
  bool cancel() {
    if (state.confirmForget == null) return false;
    state = state.copyWith(confirmForget: () => null);
    return true;
  }

  Future<void> _forget(SavedNetwork network) async {
    state = state.copyWith(confirmForget: () => null);
    try {
      final result = await ref
          .read(playerBackendProvider)
          .forgetWifi(network.id);
      if (result == ForgetResult.last) _note(WifiNote.lastNetwork);
      if (result == ForgetResult.failed) _note(WifiNote.failed);
    } on Object catch (e) {
      debugPrint('wifi forget: $e');
      _note(WifiNote.failed);
    }
    _reload();
  }

  @override
  Future<void> search() async {
    if (!ref.mounted || state.searching) return;
    state = state.copyWith(searching: true);
    // Done when the service says Wi-Fi changed (the list comes again).
    try {
      await ref.read(playerBackendProvider).scanWifi();
    } on Object catch (e) {
      debugPrint('wifi search: $e');
      if (ref.mounted) state = state.copyWith(searching: false);
    }
  }

  void _note(WifiNote? note) {
    if (ref.mounted) state = state.copyWith(note: () => note);
  }

  void _reload() {
    if (ref.mounted) ref.invalidate(wifiInfoProvider);
  }
}
