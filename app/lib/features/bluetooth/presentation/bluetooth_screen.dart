import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/button_hint.dart';
import '../../../core/widgets/confirm_overlay.dart';
import '../../../core/widgets/themed_page.dart';
import '../../../l10n/app_localizations.dart';
import 'bluetooth_view_model.dart';

/// Parent mode → Bluetooth. Up/down pick a row; on the first, left/right or
/// A switch Bluetooth; on a paired device A connects it (or disconnects the
/// one playing) and X forgets it (after asking); on one nearby A pairs and
/// connects it; Y searches again; B goes back. Searches while it shows.
class BluetoothScreen extends ConsumerStatefulWidget {
  const BluetoothScreen({super.key});

  @override
  ConsumerState<BluetoothScreen> createState() => _BluetoothScreenState();
}

class _BluetoothScreenState extends ConsumerState<BluetoothScreen> {
  final _rows = <int, GlobalKey>{};

  void _reveal(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _rows[index]?.currentContext;
      if (row == null || !mounted) return;
      Scrollable.ensureVisible(
        row,
        alignment: 0.5,
        duration: const Duration(milliseconds: 120),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(bluetoothViewModelProvider);
    ref.listen(
      bluetoothViewModelProvider.select((s) => s.selected),
      (_, i) => _reveal(i),
    );
    final BluetoothActions actions = ref.read(
      bluetoothViewModelProvider.notifier,
    );
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;
    final info = state.info;
    final row = state.selectedRow;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.b when actions.cancel():
          break;
        case _ when state.confirmForget != null && a != PadAction.a:
          break; // only A or B while asking
        case PadAction.up:
          actions.moveSelection(-1);
        case PadAction.down:
          actions.moveSelection(1);
        case PadAction.left || PadAction.right when row is BluetoothSwitchRow:
          actions.setEnabled(a == PadAction.right);
        case PadAction.a:
          actions.activate();
        case PadAction.x:
          actions.askForget();
        case PadAction.y when state.showsDevices:
          actions.search();
        case PadAction.b:
          goBack(context);
        case PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    Widget header(String text, {String? trailing}) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: style.body.copyWith(color: style.dim),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 12),
            Text(
              trailing,
              key: const ValueKey('bluetooth-searching'),
              style: style.body.copyWith(color: style.dim),
            ),
          ],
        ],
      ),
    );

    Widget line(String text, {Key? key}) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
      child: Text(
        text,
        key: key,
        style: style.body.copyWith(color: style.dim),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
    );

    final rows = state.rows;
    final children = <Widget>[];
    for (final (i, r) in rows.indexed) {
      if (r is PairedRow && i == 1) children.add(header(l10n.myDevices));
      if (r is FoundRow && rows[i - 1] is! FoundRow) {
        children.add(
          header(
            l10n.nearbyDevices,
            trailing: (info?.scanning ?? false) ? l10n.searching : null,
          ),
        );
      }
      children.add(
        KeyedSubtree(
          key: _rows.putIfAbsent(i, GlobalKey.new),
          child: _row(r, info, i == state.selected, style, l10n),
        ),
      );
    }
    if (info != null) {
      if (!info.available) {
        // The status line says so.
      } else if (!info.enabled) {
        children.add(line(l10n.bluetoothOffNote));
      } else if (info.nearby.isEmpty) {
        children
          ..add(header(l10n.nearbyDevices))
          ..add(
            line(
              info.scanning ? l10n.searching : l10n.bluetoothNothingFound,
              key: const ValueKey('bluetooth-nearby-note'),
            ),
          );
      }
    }

    final device = switch (row) {
      PairedRow(:final device) || FoundRow(:final device) => device,
      BluetoothSwitchRow() => null,
    };
    final note = switch (state.note) {
      BluetoothNote.turnOnFirst => l10n.turnBluetoothOnFirst,
      BluetoothNote.failed => l10n.somethingWentWrong,
      null when device?.busy == null => switch (device?.error) {
        BluetoothError.notFound => l10n.btNotFoundNote,
        BluetoothError.pairingMode => l10n.btPairingModeNote,
        BluetoothError.pairedElsewhere => l10n.btPairedElsewhereNote,
        BluetoothError.notAudio => l10n.btNotAudioNote,
        BluetoothError.failed => l10n.btFailedNote,
        null => null,
      },
      null => null,
    };

    final String? aLabel = switch (row) {
      BluetoothSwitchRow() => l10n.switchOnOff,
      _ when device?.busy != null => null,
      PairedRow(:final device) when device.connected => l10n.disconnect,
      PairedRow() => l10n.connect,
      FoundRow() => l10n.pair,
    };

    return ThemedPage(
      quiet: true,
      child: PadListener(
        onAction: onAction,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 28, 32, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.bluetooth, style: style.screenTitle),
                  const SizedBox(height: 4),
                  Text(
                    _status(info, l10n),
                    key: const ValueKey('bluetooth-status'),
                    style: style.body.copyWith(color: style.dim),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    ),
                  ),
                  if (note != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        note,
                        key: const ValueKey('bluetooth-note'),
                        style: style.body.copyWith(
                          color: state.note != null ? style.accent : style.dim,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (aLabel != null)
                        ButtonHint(button: 'A', label: aLabel),
                      if (row is PairedRow) ...[
                        const SizedBox(width: 20),
                        ButtonHint(button: 'X', label: l10n.forget),
                      ],
                      if (state.showsDevices) ...[
                        const SizedBox(width: 20),
                        ButtonHint(button: 'Y', label: l10n.search),
                      ],
                      const SizedBox(width: 20),
                      ButtonHint(button: 'B', label: l10n.back),
                    ],
                  ),
                ],
              ),
            ),
            if (state.confirmForget case final device?)
              ConfirmOverlay(
                question: l10n.forgetDevice(device.label(l10n)),
                note: device.connected
                    ? l10n.forgetPlayingNote
                    : l10n.forgetDeviceNote,
                confirm: l10n.forget,
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    BluetoothRow row,
    BluetoothInfo? info,
    bool selected,
    HelmaStyle style,
    AppLocalizations l10n,
  ) => switch (row) {
    BluetoothSwitchRow() => style.listRow(
      icon: (info?.enabled ?? false)
          ? Icons.bluetooth_rounded
          : Icons.bluetooth_disabled_rounded,
      label: l10n.bluetooth,
      selected: selected,
      value: RowChoice((info?.enabled ?? false) ? l10n.on : l10n.off),
    ),
    PairedRow(:final device) => style.listRow(
      icon: device.icon,
      label: device.label(l10n),
      selected: selected,
      value: _value(device, info, selected, l10n, found: false),
    ),
    FoundRow(:final device) => style.listRow(
      icon: device.icon,
      label: device.label(l10n),
      selected: selected,
      value: _value(device, info, selected, l10n, found: true),
    ),
  };

  static RowValue _value(
    BluetoothDevice d,
    BluetoothInfo? info,
    bool selected,
    AppLocalizations l10n, {
    required bool found,
  }) {
    final text = switch (d) {
      BluetoothDevice(busy: BluetoothBusy.pairing) => l10n.pairing,
      BluetoothDevice(busy: BluetoothBusy.connecting) => l10n.connecting,
      BluetoothDevice(busy: BluetoothBusy.disconnecting) => l10n.disconnecting,
      BluetoothDevice(connected: true) =>
        info?.audio == AudioRoute.bluetooth ? l10n.playingHere : l10n.connected,
      BluetoothDevice(:final error?) => error.short(l10n),
      _ when found => '',
      _ => l10n.notConnected,
    };
    return RowDetail(
      text,
      warn: d.error != null && d.busy == null && !d.connected && !selected,
    );
  }

  static String _status(BluetoothInfo? info, AppLocalizations l10n) =>
      switch (info) {
        null => '',
        BluetoothInfo(available: false) => l10n.bluetoothUnavailable,
        BluetoothInfo(enabled: false) => l10n.bluetoothIsOff,
        BluetoothInfo(:final connected?) => l10n.soundOnDevice(
          connected.label(l10n),
        ),
        _ => l10n.soundOnGpi,
      };
}

extension BluetoothDeviceLabel on BluetoothDevice {
  /// Its name, or what it is when it has none.
  String label(AppLocalizations l10n) =>
      name ??
      switch (kind) {
        BluetoothKind.headphones => l10n.headphones,
        BluetoothKind.speaker => l10n.speaker,
      };

  IconData get icon => switch (kind) {
    BluetoothKind.headphones => Icons.headphones_rounded,
    BluetoothKind.speaker => Icons.speaker_rounded,
  };
}

extension on BluetoothError {
  /// For the device's row; the note under the list says more.
  String short(AppLocalizations l10n) => switch (this) {
    BluetoothError.notFound => l10n.btNotFound,
    BluetoothError.pairingMode => l10n.btPairingMode,
    BluetoothError.pairedElsewhere => l10n.btPairedElsewhere,
    BluetoothError.notAudio => l10n.btNotAudio,
    BluetoothError.failed => l10n.couldNotConnect,
  };
}
