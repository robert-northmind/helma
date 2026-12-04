import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/settings/max_volume.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/themed_page.dart';
import '../../../l10n/app_localizations.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../settings/presentation/settings_view_model.dart';

/// Parent mode → Max volume: which of speaker and headphones is in use (the
/// case doesn't tell), and the loudest each may play, and a Bluetooth
/// device. Left/right (and A) switch each row in place; it applies at once.
/// While a Bluetooth device plays, a line says its max applies.
class MaxVolumeScreen extends ConsumerWidget {
  const MaxVolumeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(maxVolumeViewModelProvider);
    final SettingsActions actions = ref.read(
      maxVolumeViewModelProvider.notifier,
    );
    final limits = ref.watch(maxVolumeProvider).value;
    final MaxVolumeNotifier volumes = ref.read(maxVolumeProvider.notifier);
    final l10n = context.l10n;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.up:
          actions.moveSelection(-1);
        case PadAction.down:
          actions.moveSelection(1);
        case PadAction.left || PadAction.right || PadAction.a:
          // A steps up like right, and stops at the top.
          final delta = a == PadAction.left ? -1 : 1;
          switch (state.selectedRow.topic) {
            case SettingsTopic.volumeSpeaker:
              volumes.change(VolumeOutput.speaker, delta);
            case SettingsTopic.volumeHeadphones:
              volumes.change(VolumeOutput.headphones, delta);
            case SettingsTopic.volumeBluetooth:
              volumes.change(VolumeOutput.bluetooth, delta);
            default:
              volumes.switchOutput();
          }
        case PadAction.b:
          goBack(context);
        case PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    return ThemedPage(
      quiet: true,
      child: PadListener(
        onAction: onAction,
        child: SettingsList(
          title: l10n.maxVolume,
          state: state,
          footer: limits?.inUse == VolumeOutput.bluetooth
              ? l10n.bluetoothVolumeNote
              : null,
          value: (row) => switch ((row.topic, limits)) {
            (_, null) => const RowDetail(''),
            (SettingsTopic.volumeSpeaker, final v?) => RowChoice(
              percentLabel(v.speaker),
            ),
            (SettingsTopic.volumeHeadphones, final v?) => RowChoice(
              percentLabel(v.headphones),
            ),
            (SettingsTopic.volumeBluetooth, final v?) => RowChoice(
              percentLabel(v.bluetooth),
            ),
            (_, final v?) => RowChoice(v.active.label(l10n)),
          },
        ),
      ),
    );
  }
}

String percentLabel(int percent) => '$percent %';

extension VolumeOutputLabel on VolumeOutput {
  String label(AppLocalizations l10n) => switch (this) {
    VolumeOutput.speaker => l10n.speaker,
    VolumeOutput.headphones => l10n.headphones,
    VolumeOutput.bluetooth => l10n.bluetooth,
  };
}

/// The rows of Parent mode → Max volume.
final maxVolumeViewModelProvider =
    NotifierProvider.autoDispose<MaxVolumeViewModel, SettingsUiState>(
      MaxVolumeViewModel.new,
    );

class MaxVolumeViewModel extends Notifier<SettingsUiState>
    implements SettingsActions {
  @override
  SettingsUiState build() => const SettingsUiState(
    rows: [
      SettingsRow(Icons.swap_horiz_rounded, SettingsTopic.volumeOutput),
      SettingsRow(Icons.volume_up_rounded, SettingsTopic.volumeSpeaker),
      SettingsRow(Icons.headphones_rounded, SettingsTopic.volumeHeadphones),
      SettingsRow(Icons.bluetooth_rounded, SettingsTopic.volumeBluetooth),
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
