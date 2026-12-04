import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/settings/max_volume.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/themed_page.dart';
import '../../listen_timer/domain/timer_left.dart';
import '../../bluetooth/presentation/bluetooth_screen.dart';
import '../../bluetooth/presentation/bluetooth_view_model.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../settings/presentation/settings_view_model.dart';
import '../../wifi/presentation/wifi_view_model.dart';
import '../domain/parent_lock.dart';
import 'max_volume_screen.dart';
import 'pin_pad.dart';
import 'pin_view_model.dart';

/// Settings for parents only: asks for the parent PIN (the first time,
/// has one chosen), then lists Timer, Manage library, Learning, Wi-Fi,
/// Bluetooth, Max volume, Software update and Change PIN. Locks again on
/// leaving it or when the screen sleeps.
class ParentModeScreen extends ConsumerWidget {
  const ParentModeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unlocked = ref.watch(parentLockProvider) != null;
    return ThemedPage(
      quiet: true,
      child: unlocked
          ? const _Menu()
          : PinPad(
              purpose: PinPurpose.unlock,
              title: context.l10n.parentMode,
              // The lock opening rebuilds this screen as the menu.
              onDone: () {},
            ),
    );
  }
}

class _Menu extends ConsumerWidget {
  const _Menu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(parentModeViewModelProvider);
    final SettingsActions actions = ref.read(
      parentModeViewModelProvider.notifier,
    );
    final wifi = ref.watch(wifiInfoProvider).value;
    final bluetooth = ref.watch(bluetoothInfoProvider).value;
    final maxVolume = ref.watch(maxVolumeProvider).value;
    final timerLeft = ref.watch(timerLeftProvider);
    final l10n = context.l10n;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.up:
          actions.moveSelection(-1);
        case PadAction.down:
          actions.moveSelection(1);
        case PadAction.a when state.selectedRow.route != null:
          context.go(state.selectedRow.route!);
        case PadAction.b:
          goBack(context);
        case PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    return PadListener(
      onAction: onAction,
      child: SettingsList(
        title: l10n.parentMode,
        state: state,
        value: (row) => switch (row.topic) {
          SettingsTopic.wifi when wifi != null => RowDetail(switch (wifi) {
            WifiInfo(enabled: false) => l10n.off,
            WifiInfo(link: WifiLink.connected, :final network?) => network,
            WifiInfo(link: WifiLink.connecting) => l10n.connecting,
            WifiInfo(link: WifiLink.hotspot) => l10n.hotspot,
            _ => l10n.notConnected,
          }),
          SettingsTopic.bluetooth when bluetooth != null => RowDetail(
            switch (bluetooth) {
              BluetoothInfo(enabled: false) => l10n.off,
              BluetoothInfo(:final connected?) => connected.label(l10n),
              _ => l10n.notConnected,
            },
          ),
          SettingsTopic.timer => RowDetail(
            timerLeft == null
                ? l10n.off
                : l10n.timerLeft(shortLength(timerLeft, l10n)),
          ),
          // What applies now, e.g. "Headphones · 50 %".
          SettingsTopic.maxVolume when maxVolume != null => RowDetail(
            '${maxVolume.inUse.label(l10n)} · '
            '${percentLabel(maxVolume.percent(maxVolume.inUse))}',
          ),
          _ => null,
        },
      ),
    );
  }
}

/// Change PIN: a new one, twice; back to Parent mode once stored.
class ChangePinScreen extends StatelessWidget {
  const ChangePinScreen({super.key});

  @override
  Widget build(BuildContext context) => ThemedPage(
    quiet: true,
    child: PinPad(
      purpose: PinPurpose.change,
      title: context.l10n.changePin,
      onDone: () => goBack(context),
    ),
  );
}
