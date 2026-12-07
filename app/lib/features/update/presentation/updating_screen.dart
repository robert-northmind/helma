import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/button_hint.dart';
import '../../../core/widgets/themed_page.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/update_status.dart';
import 'update_art.dart';

/// An update installs, or has ended and nobody has seen how. The router
/// keeps this over every screen while that is so ([UpdateInfo.covers]),
/// also after the restart an install brings, so the new UI carries on
/// where the old one stopped.
///
/// While it installs: what the updater is doing with which version, how
/// far the whole install is, and about how long it still takes; no button
/// does anything. After it: how it went, until A.
class UpdatingScreen extends ConsumerWidget {
  const UpdatingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(updateStatusProvider);
    final notice = info?.notice;
    final locked = info?.phase.locked ?? false;
    return ThemedPage(
      quiet: true,
      child: PadListener(
        takesEveryButton: true,
        onAction: (a) {
          // Nothing stops an install. Its result stays until A says OK.
          if (!locked && notice != null && a == PadAction.a) {
            ref.read(updateStatusProvider.notifier).seen();
          }
          return true;
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 16),
          child: switch ((info, notice)) {
            (final info?, _) when locked => _Installing(info: info),
            (_, final notice?) => _Result(notice: notice),
            _ => const SizedBox(), // the router moves on
          },
        ),
      ),
    );
  }
}

/// How long a whole install takes on the Pi Zero 2 W: 19 s to copy and
/// check, 79 s to unpack and link, 44 s to restart and prove healthy.
const installTakes = Duration(seconds: 150);

class _Installing extends StatelessWidget {
  const _Installing({required this.info});
  final UpdateInfo info;

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;
    final progress = info.progress;
    // The version being installed, never the one that runs.
    final target = info.available?.version;
    final version = target == null ? '' : versionLabel(target);
    final headline = switch ((info.step, info.phase)) {
      (UpdateStep.rollback, _) => l10n.updateStepRollback(version),
      (UpdateStep.check, _) => l10n.updateStepCheck(version),
      (UpdateStep.restart, _) ||
      (null, UpdatePhase.restarting) => l10n.updateStepRestart(version),
      (UpdateStep.copy, _) ||
      (null, UpdatePhase.verifying) => l10n.updateStepCopy(version),
      _ => l10n.updateStepInstall(version),
    };
    final left = progress == null
        ? null
        : installTakes * (1 - progress.clamp(0.0, 1.0));
    final time = switch (left) {
      _ when info.step == UpdateStep.rollback => null,
      null => l10n.updateTakes,
      < const Duration(seconds: 40) => l10n.updateAlmostDone,
      _ => l10n.updateTimeLeft((left.inSeconds / 60).round().clamp(1, 9)),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.softwareUpdate, style: style.screenTitle),
        const Spacer(),
        Center(
          child: UpdateArt(
            // Going back: nothing is being built.
            progress: info.step == UpdateStep.rollback ? 0 : progress,
            color: style.text,
            accent: style.accent,
            radius: style.coverRadius * 50,
          ),
        ),
        const SizedBox(height: 26),
        Text(
          headline,
          key: const ValueKey('update-step'),
          style: style.title,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 16),
        if (progress != null && info.step != UpdateStep.rollback)
          ClipRRect(
            borderRadius: BorderRadius.circular(style.coverRadius * 75),
            child: LinearProgressIndicator(
              key: const ValueKey('update-install-progress'),
              value: progress,
              minHeight: 12,
              color: style.accent,
              backgroundColor: style.dim.withValues(alpha: 0.3),
            ),
          )
        else
          const SizedBox(height: 12),
        const SizedBox(height: 14),
        Text(
          [?time, l10n.updateDontSwitchOff].join(' '),
          key: const ValueKey('update-time'),
          style: style.body.copyWith(color: style.dim),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const Spacer(),
        // Where the button hints are on other screens: none here.
        const SizedBox(height: 28),
      ],
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({required this.notice});
  final UpdateNotice notice;

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;
    final done = notice.result == UpdateResult.done;
    final why = notice.result == UpdateResult.failed
        ? updateErrorText(notice.error, l10n)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.softwareUpdate, style: style.screenTitle),
        const Spacer(),
        Icon(
          done ? Icons.check_circle_rounded : Icons.warning_rounded,
          size: 96,
          color: style.accent,
        ),
        const SizedBox(height: 20),
        Text(
          updateNoticeText(notice, l10n),
          key: const ValueKey('update-result'),
          style: style.title,
          textAlign: TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        if (why != null) ...[
          const SizedBox(height: 12),
          Text(
            why,
            key: const ValueKey('update-result-why'),
            style: style.body.copyWith(color: style.dim),
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        const Spacer(),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [ButtonHint(button: 'A', label: l10n.ok)],
        ),
      ],
    );
  }
}

/// How an install ended, in a sentence.
String updateNoticeText(UpdateNotice notice, AppLocalizations l10n) {
  final version = notice.version == null ? '' : versionLabel(notice.version!);
  return switch (notice.result) {
    UpdateResult.done => l10n.updateDone(version),
    UpdateResult.rolledBack => l10n.updateRolledBack(version),
    UpdateResult.failed => l10n.updateFailed,
  };
}

/// Why a check or an install failed, for a parent.
String updateErrorText(UpdateError? error, AppLocalizations l10n) =>
    switch (error) {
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
