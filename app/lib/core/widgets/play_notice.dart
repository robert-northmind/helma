import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../backend/backend_providers.dart';
import '../backend/models.dart';
import '../theme/app_theme.dart';

/// Says for a few seconds, over any screen, why a Spotify item didn't
/// start. Nothing while there is nothing to say.
class PlayNotice extends ConsumerWidget {
  const PlayNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final failure = ref.watch(playFailureProvider);
    if (failure == null) return const SizedBox();
    final l10n = AppLocalizations.of(context);
    final style = HelmaStyle.of(context);
    final offline = failure.reason == PlayFailReason.offline;
    return Center(
      child: Container(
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
            if (offline)
              Icon(Icons.wifi_off, size: 30, color: style.statusText.color)
            else
              style.sourceMark(30),
            const SizedBox(width: 14),
            Flexible(
              child: Text(
                offline ? l10n.spotifyNeedsWifi : l10n.spotifyCantPlay,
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
