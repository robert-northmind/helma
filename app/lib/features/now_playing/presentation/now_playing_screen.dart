import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/themed_page.dart';
import '../../../l10n/app_localizations.dart';
import 'now_playing_view_model.dart';
import 'widgets/progress_source.dart';

/// Now playing, or the page of a cover opened from the library ([itemId]).
/// A cover's page only shows where it would start; A plays it. What a
/// phone started from Spotify shows like an item, and Y saves it.
class NowPlayingScreen extends ConsumerWidget {
  const NowPlayingScreen({super.key, this.itemId});

  final String? itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = nowPlayingViewModelProvider(itemId);
    final ui = ref.watch(provider);
    final NowPlayingActions actions = ref.read(provider.notifier);
    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.a:
          actions.playOrToggle();
        case PadAction.left:
          actions.skipPressed(-1);
        case PadAction.right:
          actions.skipPressed(1);
        case PadAction.y when ui.canSave:
          context.push(Routes.saveSpotify);
        case PadAction.b:
          goBack(context);
        case PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    void onRelease(PadAction a) {
      if (a == PadAction.left) actions.skipReleased(-1);
      if (a == PadAction.right) actions.skipReleased(1);
    }

    final item = ui.item;
    final style = HelmaStyle.of(context);
    return ThemedPage(
      child: PadListener(
        onAction: onAction,
        onRelease: onRelease,
        child: ui.waiting
            ? const SizedBox.expand()
            : item == null
            ? Center(
                child: Text(context.l10n.nothingPlayedYet, style: style.title),
              )
            // Also around a cover's page, so pressing A to play it keeps
            // the page and only adds the progress.
            : ProgressSource(
                state: ui.isPreview ? null : ui.player,
                builder: (_, progress) => style.nowPlaying(
                  progress == null
                      ? _preview(item, context.l10n)
                      : switch (ui.cast) {
                          final cast? => _cast(
                            item,
                            cast,
                            ui.player,
                            progress,
                            context.l10n,
                            canSave: ui.canSave,
                          ),
                          null => _playing(
                            item,
                            ui.player,
                            progress,
                            context.l10n,
                          ),
                        },
                ),
              ),
      ),
    );
  }

  /// A cover's page: where it would start.
  static NowPlayingView _preview(LibraryItem item, AppLocalizations l10n) {
    final fresh = item.startsFromBeginning;
    return NowPlayingView(
      item: item,
      header: fresh ? l10n.ready : l10n.continuePlaying,
      line: fresh
          ? l10n.startFromBeginning
          // One-track items (often untagged files) need only the time.
          : item.trackCount > 1
          ? '${item.resumeTrackTitle} · ${formatDuration(item.resumePosition)}'
          : l10n.resumeAt(formatDuration(item.resumePosition)),
      detail: null,
      playing: false,
      progress: null,
    );
  }

  /// What a phone started from Spotify: the album, its track and artist,
  /// and Y to save it.
  static NowPlayingView _cast(
    LibraryItem item,
    SpotifyPlaying cast,
    PlayerState player,
    ValueListenable<Progress> progress,
    AppLocalizations l10n, {
    required bool canSave,
  }) => NowPlayingView(
    item: item,
    header: player.playing ? l10n.nowPlaying : l10n.paused,
    line: player.trackTitle.isEmpty ? cast.trackTitle : player.trackTitle,
    detail: cast.artist.isEmpty ? null : cast.artist,
    playing: player.playing,
    progress: progress,
    hint: canSave ? PadHint('Y', l10n.save) : null,
  );

  static NowPlayingView _playing(
    LibraryItem item,
    PlayerState player,
    ValueListenable<Progress> progress,
    AppLocalizations l10n,
  ) => NowPlayingView(
    item: item,
    header: player.starting
        ? l10n.startingToPlay
        : player.playing
        ? l10n.nowPlaying
        : l10n.paused,
    line: player.trackTitle,
    detail: l10n.trackOf(player.trackIndex + 1, player.trackCount),
    playing: player.playing,
    loading: player.starting,
    progress: progress,
  );
}
