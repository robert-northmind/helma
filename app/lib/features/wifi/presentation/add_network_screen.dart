import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/button_hint.dart';
import '../../../core/widgets/qr_code.dart';
import '../../../core/widgets/themed_page.dart';
import '../../../l10n/app_localizations.dart';
import 'add_network_view_model.dart';

/// How long "Connected to …" shows before going back to the Wi-Fi list.
final addNetworkDoneDelayProvider = Provider<Duration>(
  (_) => const Duration(seconds: 2),
);

/// Add network: a QR code for a phone, which sends [ssid]'s password; how
/// joining goes underneath. Back to the Wi-Fi list once joined. B goes
/// back.
class AddNetworkScreen extends ConsumerWidget {
  const AddNetworkScreen({super.key, required this.ssid});
  final String ssid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(addNetworkViewModelProvider(ssid));
    ref.listen(
      addNetworkViewModelProvider(ssid).select((s) => s.adding?.state),
      (_, next) async {
        if (next != AddingState.connected) return;
        await Future<void>.delayed(ref.read(addNetworkDoneDelayProvider));
        if (context.mounted) goBack(context);
      },
    );
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.b:
          goBack(context);
        case PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    final site = state.site;
    return ThemedPage(
      quiet: true,
      child: PadListener(
        onAction: onAction,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.addNetwork, style: style.screenTitle),
              Expanded(
                child: switch (state) {
                  AddNetworkUiState(failed: true) => _Message(
                    Icons.error_outline_rounded,
                    l10n.somethingWentWrong,
                  ),
                  AddNetworkUiState(started: false) => _Message(
                    Icons.wifi_off_rounded,
                    l10n.cantAddNetwork,
                  ),
                  AddNetworkUiState(started: null) ||
                  AddNetworkUiState(site: null) => const SizedBox(),
                  // Offline, unless the GPi is away joining the new one.
                  _
                      when site!.wifiUrl == null &&
                          state.adding?.state != AddingState.connecting &&
                          state.adding?.state != AddingState.connected =>
                    _Message(Icons.wifi_off_rounded, l10n.addNeedsWifi),
                  _ => _HowTo(state: state),
                },
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [ButtonHint(button: 'B', label: l10n.back)],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HowTo extends StatelessWidget {
  const _HowTo({required this.state});
  final AddNetworkUiState state;

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;
    final site = state.site!;
    final adding = state.adding;
    final bold = TextStyle(fontWeight: FontWeight.w700, color: style.text);
    final failed = adding?.state == AddingState.failed;
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: site.wifiUrl != null
              ? QrCodeView(data: site.wifiUrl!)
              : const SizedBox.square(dimension: 240),
        ),
        const SizedBox(width: 28),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.scanWithPhone, style: style.title),
              const SizedBox(height: 8),
              _marked(l10n.typePasswordThere, state.ssid, style, bold),
              const SizedBox(height: 6),
              _marked(l10n.orOpenAddress, site.wifiAddress, style, bold),
              const SizedBox(height: 8),
              Text(
                l10n.code(site.code),
                style: style.title.copyWith(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: style.accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _status(adding, state.ssid, l10n),
                key: const ValueKey('add-status'),
                style: style.body.copyWith(
                  color: failed ? style.accent : style.text,
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              // Room for a longer error: the phone got here already.
              if (!failed) ...[
                const SizedBox(height: 6),
                Text(
                  l10n.addSameWifiNote,
                  style: style.body.copyWith(color: style.dim),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// [text] (a localized sentence around [value]) with [value] in bold.
  static Widget _marked(
    String Function(String) text,
    String value,
    HelmaStyle style,
    TextStyle bold,
  ) {
    const mark = '\u0000';
    final [before, after] = text(mark).split(mark);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: before),
          TextSpan(text: value, style: bold),
          TextSpan(text: after),
        ],
      ),
      style: style.body,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  static String _status(
    AddingNetwork? adding,
    String ssid,
    AppLocalizations l10n,
  ) => switch (adding) {
    null ||
    AddingNetwork(state: AddingState.waiting) => l10n.waitingForPassword,
    AddingNetwork(state: AddingState.connecting) => l10n.wifiConnectingTo(ssid),
    AddingNetwork(state: AddingState.connected) => l10n.wifiConnectedTo(ssid),
    AddingNetwork(error: WifiError.wrongPassword) => l10n.passwordDidntWork,
    AddingNetwork(error: WifiError.notFound) => l10n.addNotFound,
    AddingNetwork() => l10n.addFailed,
  };
}

class _Message extends StatelessWidget {
  const _Message(this.icon, this.message);
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Icon(icon, size: 72, color: HelmaStyle.of(context).dim),
      const SizedBox(height: 16),
      Text(
        message,
        style: HelmaStyle.of(context).title,
        textAlign: TextAlign.center,
      ),
    ],
  );
}
