import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';
import '../../../core/backend/player_backend.dart';

/// Bluetooth as the service reports it; asked again when it says Bluetooth
/// changed. Parent mode's Bluetooth row shows it too.
final bluetoothInfoProvider = FutureProvider.autoDispose<BluetoothInfo>((ref) {
  final backend = ref.watch(playerBackendProvider);
  final changes = backend.bluetoothChanges.listen((_) => ref.invalidateSelf());
  ref.onDispose(changes.cancel);
  return backend.bluetooth();
});

/// A selectable row of the Bluetooth screen.
sealed class BluetoothRow extends Equatable {
  const BluetoothRow();
}

/// Bluetooth on/off.
class BluetoothSwitchRow extends BluetoothRow {
  const BluetoothSwitchRow();
  @override
  List<Object?> get props => const [];
}

/// A paired device.
class PairedRow extends BluetoothRow {
  const PairedRow(this.device);
  final BluetoothDevice device;
  @override
  List<Object?> get props => [device];
}

/// A device found nearby that isn't paired.
class FoundRow extends BluetoothRow {
  const FoundRow(this.device);
  final BluetoothDevice device;
  @override
  List<Object?> get props => [device];
}

/// A short line under the list after a press that did nothing.
enum BluetoothNote { turnOnFirst, failed }

class BluetoothUiState extends Equatable {
  const BluetoothUiState({
    this.info,
    this.selected = 0,
    this.confirmForget,
    this.note,
  });

  /// Null until the service answered.
  final BluetoothInfo? info;
  final int selected;

  /// Asking whether to forget this one (A yes, B no).
  final BluetoothDevice? confirmForget;
  final BluetoothNote? note;

  /// On, and there is Bluetooth to use: the lists show.
  bool get showsDevices =>
      (info?.enabled ?? false) && (info?.available ?? false);

  List<BluetoothRow> get rows => [
    const BluetoothSwitchRow(),
    if (info case final info? when showsDevices) ...[
      for (final d in info.devices) PairedRow(d),
      for (final d in info.nearby) FoundRow(d),
    ],
  ];

  BluetoothRow get selectedRow => rows[selected.clamp(0, rows.length - 1)];

  BluetoothUiState copyWith({
    BluetoothInfo? info,
    int? selected,
    BluetoothDevice? Function()? confirmForget,
    BluetoothNote? Function()? note,
  }) => BluetoothUiState(
    info: info ?? this.info,
    selected: selected ?? this.selected,
    confirmForget: confirmForget != null ? confirmForget() : this.confirmForget,
    note: note != null ? note() : this.note,
  );

  @override
  List<Object?> get props => [info, selected, confirmForget, note];
}

abstract interface class BluetoothActions {
  void moveSelection(int delta);

  /// A: switch Bluetooth; on a paired device, disconnect it if it plays,
  /// else connect it; on one nearby, pair and connect it; while asking to
  /// forget, forget it. Nothing while a device is busy.
  Future<void> activate();

  /// Left/right on the switch row. Switching on starts a search.
  Future<void> setEnabled(bool on);

  /// X: ask whether to forget the selected paired device.
  void askForget();

  /// B while asking: keep it. True if there was something to cancel.
  bool cancel();

  /// Y: look for devices again.
  Future<void> search();
}

final bluetoothViewModelProvider =
    NotifierProvider.autoDispose<BluetoothViewModel, BluetoothUiState>(
      BluetoothViewModel.new,
    );

/// Parent mode → Bluetooth: on/off, paired devices (A connects or
/// disconnects, X forgets after asking) and others found nearby (A pairs
/// and connects). Searches while it shows; the selection stays on the same
/// device when the lists reorder or it moves from nearby to paired.
class BluetoothViewModel extends Notifier<BluetoothUiState>
    implements BluetoothActions {
  @override
  BluetoothUiState build() {
    ref.listen(bluetoothInfoProvider, (_, next) {
      if (next.value case final info?) _show(info);
    });
    final backend = ref.read(playerBackendProvider);
    // Look around while the screen shows (the service refuses while off).
    Future.microtask(search);
    ref.onDispose(() => unawaited(_stopScan(backend)));
    return BluetoothUiState(info: ref.read(bluetoothInfoProvider).value);
  }

  static Future<void> _stopScan(PlayerBackend backend) async {
    try {
      await backend.setBluetoothScan(false);
    } on Object catch (e) {
      debugPrint('bluetooth stop search: $e');
    }
  }

  void _show(BluetoothInfo info) {
    final keep = state.selectedRow;
    final next = state.copyWith(info: info);
    final rows = next.rows;
    var index = rows.indexWhere((r) => _same(r, keep));
    if (index < 0) index = state.selected.clamp(0, rows.length - 1);
    // Asking about one that is gone: nothing to ask.
    final asking = state.confirmForget;
    final gone = asking != null && !info.devices.any((d) => d.id == asking.id);
    state = next.copyWith(
      selected: index,
      confirmForget: gone ? () => null : null,
    );
  }

  static String? _id(BluetoothRow r) => switch (r) {
    PairedRow(:final device) || FoundRow(:final device) => device.id,
    BluetoothSwitchRow() => null,
  };

  static bool _same(BluetoothRow a, BluetoothRow b) =>
      (a is BluetoothSwitchRow && b is BluetoothSwitchRow) ||
      (_id(a) != null && _id(a) == _id(b));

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
    if (state.confirmForget case final device?) return _forget(device);
    switch (state.selectedRow) {
      case BluetoothSwitchRow():
        await setEnabled(!(state.info?.enabled ?? false));
      case PairedRow(:final device) || FoundRow(:final device)
          when device.busy != null:
        break; // wait for it
      case PairedRow(:final device) when device.connected:
        await _run(
          'disconnect',
          () => ref.read(playerBackendProvider).disconnectBluetooth(device.id),
        );
      case PairedRow(:final device) || FoundRow(:final device):
        await _run('connect', () async {
          final started = await ref
              .read(playerBackendProvider)
              .connectBluetooth(device.id);
          if (!started) _note(BluetoothNote.turnOnFirst);
        });
    }
  }

  @override
  Future<void> setEnabled(bool on) async {
    if (state.info?.enabled == on) return;
    await _run('on=$on', () async {
      await ref.read(playerBackendProvider).setBluetoothEnabled(on);
      if (on && ref.mounted) unawaited(search());
    });
  }

  @override
  void askForget() {
    if (state.selectedRow case PairedRow(:final device)) {
      state = state.copyWith(confirmForget: () => device, note: () => null);
    }
  }

  @override
  bool cancel() {
    if (state.confirmForget == null) return false;
    state = state.copyWith(confirmForget: () => null);
    return true;
  }

  Future<void> _forget(BluetoothDevice device) async {
    state = state.copyWith(confirmForget: () => null);
    await _run('forget', () async {
      final result = await ref
          .read(playerBackendProvider)
          .forgetBluetooth(device.id);
      if (result == ForgetResult.failed) _note(BluetoothNote.failed);
    });
  }

  @override
  Future<void> search() async {
    if (!ref.mounted) return;
    try {
      await ref.read(playerBackendProvider).setBluetoothScan(true);
    } on Object catch (e) {
      debugPrint('bluetooth search: $e');
    }
    _reload();
  }

  /// Runs [what] with the note cleared; a failure notes it. Reads again
  /// after.
  Future<void> _run(String name, Future<void> Function() what) async {
    _note(null);
    try {
      await what();
    } on Object catch (e) {
      debugPrint('bluetooth $name: $e');
      _note(BluetoothNote.failed);
    }
    _reload();
  }

  void _note(BluetoothNote? note) {
    if (ref.mounted) state = state.copyWith(note: () => note);
  }

  void _reload() {
    if (ref.mounted) ref.invalidate(bluetoothInfoProvider);
  }
}
