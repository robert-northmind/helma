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
import 'update_view_model.dart';
import 'updating_screen.dart';

/// Parent mode → Software update. Looks for a newer version when it opens;
/// A installs the one found (after asking) or looks again; B goes back, or
/// stops a download. Once the download is done the install has its own
/// screen ([UpdatingScreen]), which the router puts over this one.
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
                      const SizedBox(width: 20),
                      ButtonHint(
                        button: 'B',
                        label: phase == UpdatePhase.downloading
                            ? l10n.cancel
                            : l10n.back,
                      ),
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
    // The install's own screen covers this one; only on the way there.
    UpdatePhase.verifying || UpdatePhase.installing || UpdatePhase.restarting =>
      view(Icons.system_update_rounded, l10n.updateStepInstall(version)),
    UpdatePhase.failed => view(
      info.error == UpdateError.offline
          ? Icons.wifi_off_rounded
          : Icons.warning_rounded,
      updateErrorText(info.error, l10n),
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
