import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/button_hint.dart';
import '../../../core/widgets/confirm_overlay.dart';
import '../../../core/widgets/themed_page.dart';
import '../../../l10n/app_localizations.dart';
import '../../parent_mode/presentation/max_volume_screen.dart';
import 'update_notice.dart';
import 'update_view_model.dart';

/// Parent mode → Software update. Looks for a newer version when it opens;
/// A installs the one found (after asking) or looks again; B goes back, or
/// stops a download. While the install itself runs no button does
/// anything: it ends with Helma restarting.
class UpdateScreen extends ConsumerWidget {
  const UpdateScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(updateViewModelProvider);
    final UpdateActions actions = ref.read(updateViewModelProvider.notifier);
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;
    final info = state.info;
    final phase = state.phase;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.b when actions.back():
          break;
        case _ when state.confirm && a != PadAction.a:
          break; // only A or B while asking
        case _ when phase.locked:
          break; // it ends by itself
        case PadAction.a:
          actions.activate();
        case PadAction.b:
          goBack(context);
        case PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    final view = info == null ? null : _view(info, l10n, context);
    final installed = info?.version;
    final found = info?.available;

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
                  Text(l10n.softwareUpdate, style: style.screenTitle),
                  const SizedBox(height: 4),
                  Text(
                    installed == null
                        ? ''
                        : l10n.updateInstalled(versionLabel(installed)),
                    key: const ValueKey('update-installed'),
                    style: style.body.copyWith(color: style.dim),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 20),
                  if (view != null)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                view.icon,
                                size: 36,
                                color: view.warn ? style.accent : style.text,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  view.headline,
                                  key: const ValueKey('update-headline'),
                                  style: style.title,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          if (view.progress case final progress?) ...[
                            const SizedBox(height: 18),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                key: const ValueKey('update-progress'),
                                value: progress,
                                minHeight: 12,
                                color: style.accent,
                                backgroundColor: style.dim.withValues(
                                  alpha: 0.3,
                                ),
                              ),
                            ),
                          ],
                          if (view.note case final note?) ...[
                            const SizedBox(height: 14),
                            Text(
                              note,
                              key: const ValueKey('update-note'),
                              style: style.body,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                          if (view.showsNotes && found != null) ...[
                            const SizedBox(height: 14),
                            Expanded(
                              child: Text(
                                found.notes,
                                key: const ValueKey('update-notes'),
                                style: style.body.copyWith(color: style.dim),
                                overflow: TextOverflow.fade,
                              ),
                            ),
                          ],
                        ],
                      ),
                    )
                  else
                    const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (view?.a case final a?)
                        ButtonHint(button: 'A', label: a),
                      if (!phase.locked) ...[
                        const SizedBox(width: 20),
                        ButtonHint(
                          button: 'B',
                          label: phase == UpdatePhase.downloading
                              ? l10n.cancel
                              : l10n.back,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (state.confirm && found != null)
              ConfirmOverlay(
                question: l10n.updateConfirm(versionLabel(found.version)),
                note: l10n.updateConfirmNote,
                confirm: l10n.updateInstall,
              ),
          ],
        ),
      ),
    );
  }
}

/// What the screen says for a state: [a] is what A does (null: nothing).
typedef _View = ({
  IconData icon,
  String headline,
  String? note,
  double? progress,
  String? a,
  bool warn,
  bool showsNotes,
});

_View _view(UpdateInfo info, AppLocalizations l10n, BuildContext context) {
  _View view(
    IconData icon,
    String headline, {
    String? note,
    double? progress,
    String? a,
    bool warn = false,
    bool showsNotes = false,
  }) => (
    icon: icon,
    headline: headline,
    note: note,
    progress: progress,
    a: a,
    warn: warn,
    showsNotes: showsNotes,
  );

  final found = info.available;
  final version = found == null ? '' : versionLabel(found.version);
  // How the last install ended comes first, until A or leaving.
  if (info.notice case final notice?) {
    return view(
      notice.result == UpdateResult.done
          ? Icons.check_circle_rounded
          : Icons.warning_rounded,
      updateNoticeText(notice, l10n),
      note: notice.result == UpdateResult.failed
          ? _errorText(notice.error, l10n)
          : null,
      a: l10n.ok,
      warn: notice.result != UpdateResult.done,
    );
  }
  return switch (info.phase) {
    UpdatePhase.idle ||
    UpdatePhase.checking => view(Icons.search_rounded, l10n.updateChecking),
    UpdatePhase.upToDate => view(
      Icons.check_circle_rounded,
      l10n.updateUpToDate,
      a: l10n.updateCheck,
    ),
    UpdatePhase.available => view(
      Icons.system_update_rounded,
      l10n.updateAvailable(version),
      note: found?.size == null
          ? null
          : l10n.updateSize(_megabytes(found!.size!, context)),
      a: l10n.updateInstall,
      showsNotes: true,
    ),
    UpdatePhase.needsSetup => view(
      Icons.warning_rounded,
      l10n.updateNeedsSetup(version),
      a: l10n.updateCheck,
      warn: true,
    ),
    UpdatePhase.downloading => view(
      Icons.download_rounded,
      l10n.updateDownloading(
        percentLabel(((info.progress ?? 0) * 100).floor()),
      ),
      progress: info.progress ?? 0,
    ),
    UpdatePhase.verifying || UpdatePhase.installing => view(
      Icons.system_update_rounded,
      l10n.updateInstalling,
      note: l10n.updateDontSwitchOff,
      progress: null,
    ),
    UpdatePhase.restarting => view(
      Icons.restart_alt_rounded,
      l10n.updateRestarting,
      note: l10n.updateDontSwitchOff,
    ),
    UpdatePhase.failed => view(
      info.error == UpdateError.offline
          ? Icons.wifi_off_rounded
          : Icons.warning_rounded,
      _errorText(info.error, l10n),
      a: l10n.tryAgain,
      warn: true,
    ),
  };
}

String _megabytes(int bytes, BuildContext context) {
  final whole = NumberFormat.decimalPattern(
    Localizations.localeOf(context).toString(),
  );
  return '${whole.format((bytes / 1e6).ceil())} MB';
}

String _errorText(UpdateError? error, AppLocalizations l10n) => switch (error) {
  UpdateError.offline => l10n.updateOffline,
  UpdateError.unreachable => l10n.updateUnreachable,
  UpdateError.signature => l10n.updateSignature,
  UpdateError.power => l10n.updatePower,
  UpdateError.disk => l10n.updateDisk,
  UpdateError.checksum => l10n.updateChecksum,
  UpdateError.needsSetup => l10n.updateSetupFirst,
  UpdateError.interrupted => l10n.updateInterrupted,
  UpdateError.unhealthy ||
  UpdateError.failed ||
  null => l10n.somethingWentWrong,
};
