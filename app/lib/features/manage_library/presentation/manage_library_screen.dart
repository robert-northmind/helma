import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/button_hint.dart';
import '../../../core/widgets/themed_page.dart';
import 'manage_library_view_model.dart';
import '../../../core/widgets/qr_code.dart';

/// For a parent: how to open the upload site the GPi runs on the home
/// network. A phone scans the QR code; a computer types the address and
/// the code.
class ManageLibraryScreen extends ConsumerWidget {
  const ManageLibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(manageLibraryViewModelProvider);
    final ManageLibraryActions actions = ref.read(
      manageLibraryViewModelProvider.notifier,
    );
    final style = HelmaStyle.of(context);

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.y:
          actions.newCode();
        case PadAction.b:
          goBack(context);
        case PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    final info = state.info;
    return ThemedPage(
      quiet: true,
      child: PadListener(
        onAction: onAction,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.l10n.manageLibrary, style: style.screenTitle),
              Expanded(
                child: switch (info) {
                  null when state.failed => _Message(
                    Icons.error_outline_rounded,
                    context.l10n.somethingWentWrong,
                  ),
                  null => const SizedBox(),
                  UploadInfo(url: null) => _Message(
                    Icons.wifi_off_rounded,
                    context.l10n.connectWifi,
                  ),
                  _ => _HowTo(info: info),
                },
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (info?.url != null) ...[
                    ButtonHint(button: 'Y', label: context.l10n.newCode),
                    const SizedBox(width: 24),
                  ],
                  ButtonHint(button: 'B', label: context.l10n.back),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HowTo extends StatelessWidget {
  const _HowTo({required this.info});
  final UploadInfo info;

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;
    // The address in bold, wherever the language puts it.
    const mark = '\u0000';
    final [before, after] = l10n.orOpenOnComputer(mark).split(mark);
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: QrCodeView(data: info.url!),
        ),
        const SizedBox(width: 28),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.scanWithPhone, style: style.title),
              const SizedBox(height: 10),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: before),
                    TextSpan(
                      text: info.address,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: style.text,
                      ),
                    ),
                    TextSpan(text: after),
                  ],
                ),
                style: style.body,
              ),
              const SizedBox(height: 12),
              Text(
                l10n.code(info.code),
                style: style.title.copyWith(
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  color: style.accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 12),
              Text(l10n.sameWifiNote, style: style.body),
            ],
          ),
        ),
      ],
    );
  }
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
