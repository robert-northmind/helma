import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';

/// How the last install ended, for [UpdateNoticeBox]: an install ends with
/// the UI restarting, so this is what tells that it happened. Null: nothing
/// to show. Shown for [shownFor], then it counts as seen. Not while Parent
/// mode → Software update shows, which says it itself.
final updateNoticeProvider =
    NotifierProvider<UpdateNoticeNotifier, UpdateNotice?>(
      UpdateNoticeNotifier.new,
    );

class UpdateNoticeNotifier extends Notifier<UpdateNotice?> {
  static const shownFor = Duration(seconds: 8);
  Timer? _timer;

  @override
  UpdateNotice? build() {
    final backend = ref.watch(playerBackendProvider);
    final changes = backend.updateChanges.listen((_) => _read());
    ref.onDispose(() {
      changes.cancel();
      _timer?.cancel();
    });
    Future.microtask(_read);
    return null;
  }

  Future<void> _read() async {
    final backend = ref.read(playerBackendProvider);
    UpdateNotice? notice;
    try {
      notice = (await backend.update()).notice;
    } on Object catch (e) {
      debugPrint('update notice: $e');
    }
    if (!ref.mounted || notice == null || (_timer?.isActive ?? false)) return;
    final path = ref
        .read(appRouterProvider)
        .routerDelegate
        .currentConfiguration
        .uri
        .path;
    if (path == Routes.update) return;
    state = notice;
    _timer = Timer(shownFor, () {
      state = null;
      unawaited(backend.updateSeen().catchError((Object _) {}));
    });
  }
}

/// Says for a few seconds, over any screen, how the last install ended.
class UpdateNoticeBox extends ConsumerWidget {
  const UpdateNoticeBox({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notice = ref.watch(updateNoticeProvider);
    if (notice == null) return const SizedBox();
    final l10n = AppLocalizations.of(context);
    final style = HelmaStyle.of(context);
    final done = notice.result == UpdateResult.done;
    return Center(
      child: Container(
        key: const ValueKey('update-notice'),
        margin: const EdgeInsets.symmetric(horizontal: 40),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        decoration: BoxDecoration(
          color: style.statusBackground,
          border: Border.all(color: style.accent, width: 3),
          borderRadius: BorderRadius.circular(style.coverRadius * 60),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              done ? Icons.system_update_rounded : Icons.warning_rounded,
              size: 30,
              color: style.statusText.color,
            ),
            const SizedBox(width: 14),
            Flexible(
              child: Text(
                updateNoticeText(notice, l10n),
                // Above the navigator: no text defaults to inherit.
                style: style.title.copyWith(
                  color: style.statusText.color,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      ),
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
