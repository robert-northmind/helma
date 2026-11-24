import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/themed_page.dart';
import 'now_playing_view_model.dart';
import 'widgets/progress_source.dart';

/// Now playing, or the page of a cover opened from the library ([itemId]).
/// A cover's page only shows where it would start; A plays it.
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
        case PadAction.a || PadAction.start:
          actions.playOrToggle();
        case PadAction.left:
          actions.skipPressed(-1);
        case PadAction.right:
          actions.skipPressed(1);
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
        child: item == null
            ? Center(child: Text('Nothing played yet', style: style.title))
            // Also around a cover's page, so pressing A to play it keeps
            // the page and only adds the progress.
            : ProgressSource(
                state: ui.isPreview ? null : ui.player,
                builder: (_, progress) => style.nowPlaying(
                  progress == null
                      ? _preview(item)
                      : _playing(item, ui.player, progress),
                ),
              ),
      ),
    );
  }

  /// A cover's page: where it would start.
  static NowPlayingView _preview(LibraryItem item) {
    final fresh = item.startsFromBeginning;
    return NowPlayingView(
      item: item,
      header: fresh ? 'Ready' : 'Continue',
      line: fresh
          ? 'Start from the beginning'
          // One-track items (often untagged files) need only the time.
          : item.trackCount > 1
          ? '${item.resumeTrackTitle} · ${formatDuration(item.resumePosition)}'
          : 'at ${formatDuration(item.resumePosition)}',
      detail: null,
      playing: false,
      progress: null,
    );
  }

  static NowPlayingView _playing(
    LibraryItem item,
    PlayerState player,
    ValueListenable<Progress> progress,
  ) => NowPlayingView(
    item: item,
    header: player.playing ? 'Now playing' : 'Paused',
    line: player.trackTitle,
    detail: '${player.trackIndex + 1} of ${player.trackCount}',
    playing: player.playing,
    progress: progress,
  );
}
