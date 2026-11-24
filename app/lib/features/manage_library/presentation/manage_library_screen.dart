import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/button_hint.dart';
import '../../../core/widgets/themed_page.dart';
import 'manage_library_view_model.dart';
import 'widgets/qr_code.dart';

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
              Text('Manage library', style: style.screenTitle),
              Expanded(
                child: switch (info) {
                  null when state.failed => const _Message(
                    Icons.error_outline_rounded,
                    'Something went wrong. Try again in a moment.',
                  ),
                  null => const SizedBox(),
                  UploadInfo(url: null) => const _Message(
                    Icons.wifi_off_rounded,
                    'Connect the GPi to Wi-Fi to manage the library',
                  ),
                  _ => _HowTo(info: info),
                },
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (info?.url != null) ...const [
                    ButtonHint(button: 'Y', label: 'New code'),
                    SizedBox(width: 24),
                  ],
                  const ButtonHint(button: 'B', label: 'Back'),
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
              Text('Scan with a phone', style: style.title),
              const SizedBox(height: 10),
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'or open '),
                    TextSpan(
                      text: info.address,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: style.text,
                      ),
                    ),
                    const TextSpan(text: ' on a computer'),
                  ],
                ),
                style: style.body,
              ),
              const SizedBox(height: 12),
              Text(
                'Code: ${info.code}',
                style: style.title.copyWith(
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  color: style.accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'The phone or computer must be on the same Wi-Fi as the GPi. '
                'There you add, rename, move and delete stories and music.',
                style: style.body,
              ),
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
