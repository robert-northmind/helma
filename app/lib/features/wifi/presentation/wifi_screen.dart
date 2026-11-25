import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/button_hint.dart';
import '../../../core/widgets/themed_page.dart';
import '../../../l10n/app_localizations.dart';
import 'wifi_view_model.dart';

/// Parent mode → Wi-Fi. Up/down pick a row; on the first, left/right or A
/// switch Wi-Fi; on a network A joins it (one nearby with a password: Add
/// network, from a phone), X forgets a saved one (after asking), Y
/// searches again, B goes back.
class WifiScreen extends ConsumerStatefulWidget {
  const WifiScreen({super.key});

  @override
  ConsumerState<WifiScreen> createState() => _WifiScreenState();
}

class _WifiScreenState extends ConsumerState<WifiScreen> {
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
    final state = ref.watch(wifiViewModelProvider);
    ref.listen(
      wifiViewModelProvider.select((s) => s.selected),
      (_, i) => _reveal(i),
    );
    final WifiActions actions = ref.read(wifiViewModelProvider.notifier);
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
        case PadAction.left || PadAction.right when row is WifiSwitchRow:
          actions.setEnabled(a == PadAction.right);
        case PadAction.a
            when state.confirmForget == null &&
                row is NearbyRow &&
                row.network.secure &&
                !row.network.enterprise:
          context.go(Routes.addNetwork(row.network.ssid));
        case PadAction.a:
          actions.activate();
        case PadAction.x:
          actions.askForget();
        case PadAction.y:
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

    final rows = state.rows;
    final children = <Widget>[];
    for (final (i, r) in rows.indexed) {
      final header = switch (r) {
        SavedRow() when i == 1 => l10n.savedNetworks,
        NearbyRow() when rows[i - 1] is! NearbyRow => l10n.otherNetworks,
        _ => null,
      };
      if (header != null) {
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
            child: Text(header, style: style.body.copyWith(color: style.dim)),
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

    final note = switch (state.note) {
      null => null,
      WifiNote.enterprise => l10n.enterpriseNote,
      WifiNote.turnOnFirst => l10n.turnWifiOnFirst,
      WifiNote.failed => l10n.somethingWentWrong,
    };
    final notFound = row is SavedRow && row.network.error == WifiError.notFound;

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
                  Text(l10n.wifi, style: style.screenTitle),
                  const SizedBox(height: 4),
                  Text(
                    _status(info, l10n),
                    key: const ValueKey('wifi-status'),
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
                  if (note != null || notFound)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        note ?? l10n.only24GhzNote,
                        key: const ValueKey('wifi-note'),
                        style: style.body.copyWith(
                          color: note != null ? style.accent : style.dim,
                        ),
                        maxLines: 2,
                      ),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ButtonHint(
                        button: 'A',
                        label: row is WifiSwitchRow
                            ? l10n.switchOnOff
                            : l10n.connect,
                      ),
                      if (row is SavedRow) ...[
                        const SizedBox(width: 20),
                        ButtonHint(button: 'X', label: l10n.forget),
                      ],
                      if (info?.enabled ?? false) ...[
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
            if (state.confirmForget case final network?)
              _ConfirmForget(network: network),
          ],
        ),
      ),
    );
  }

  Widget _row(
    WifiRow row,
    WifiInfo? info,
    bool selected,
    HelmaStyle style,
    AppLocalizations l10n,
  ) => switch (row) {
    WifiSwitchRow() => style.listRow(
      icon: (info?.enabled ?? true)
          ? Icons.wifi_rounded
          : Icons.wifi_off_rounded,
      label: l10n.wifi,
      selected: selected,
      value: RowChoice((info?.enabled ?? true) ? l10n.on : l10n.off),
    ),
    SavedRow(:final network) => style.listRow(
      icon: network.inRange && (info?.enabled ?? true)
          ? signalIcon(network.bars)
          : Icons.wifi_off_rounded,
      label: network.name,
      selected: selected,
      value: RowDetail(
        !(info?.enabled ?? true)
            ? ''
            : network.current
            ? l10n.connected
            : network.connecting
            ? l10n.connecting
            : switch (network.error) {
                WifiError.wrongPassword => l10n.checkPassword,
                WifiError.notFound => l10n.networkNotFound,
                WifiError.timeout || WifiError.failed => l10n.couldNotConnect,
                null when !network.inRange => l10n.notInRange,
                null => '',
              },
        warn: network.error != null && !network.connecting && !selected,
      ),
    ),
    NearbyRow(:final network) => style.listRow(
      icon: signalIcon(network.bars),
      label: network.ssid,
      selected: selected,
      value: RowDetail(
        network.enterprise
            ? l10n.notSupported
            : network.secure
            ? l10n.needsPassword
            : l10n.openNetwork,
      ),
    ),
  };

  static String _status(WifiInfo? info, AppLocalizations l10n) =>
      switch (info) {
        null => '',
        WifiInfo(enabled: false) => l10n.wifiIsOff,
        WifiInfo(link: WifiLink.connected, :final network?) =>
          l10n.wifiConnectedTo(network),
        WifiInfo(link: WifiLink.connecting, :final connectingTo?) =>
          l10n.wifiConnectingTo(connectingTo),
        WifiInfo(link: WifiLink.connecting) => l10n.connecting,
        WifiInfo(link: WifiLink.unavailable) => l10n.wifiUnavailable,
        WifiInfo(link: WifiLink.hotspot) => l10n.hotspotIsOn,
        _ => l10n.notConnected,
      };
}

/// Wi-Fi signal as 1–4 bars.
IconData signalIcon(int bars) => switch (bars) {
  <= 1 => Icons.network_wifi_1_bar_rounded,
  2 => Icons.network_wifi_2_bar_rounded,
  3 => Icons.network_wifi_3_bar_rounded,
  _ => Icons.signal_wifi_4_bar_rounded,
};

/// "Forget Home?" over the list: A forgets, B keeps it.
class _ConfirmForget extends StatelessWidget {
  const _ConfirmForget({required this.network});
  final SavedNetwork network;

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;
    return Positioned.fill(
      child: ColoredBox(
        color: style.background.withValues(alpha: 0.85),
        child: Center(
          child: Container(
            width: 500,
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
            decoration: BoxDecoration(
              color: style.background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: style.accent, width: 3),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.forgetNetwork(network.name),
                  style: style.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 10),
                Text(
                  network.current
                      ? l10n.forgetCurrentNote
                      : l10n.forgetForgetNote,
                  style: style.body,
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ButtonHint(button: 'A', label: l10n.forget),
                    const SizedBox(width: 20),
                    ButtonHint(button: 'B', label: l10n.cancel),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
