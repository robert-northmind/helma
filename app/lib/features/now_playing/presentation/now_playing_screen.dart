import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/cover.dart';
import 'now_playing_view_model.dart';
import 'widgets/progress_bar.dart';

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
    final text = Theme.of(context).textTheme;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.a || PadAction.start:
          actions.playOrToggle();
        case PadAction.left:
          actions.skipPressed(-1);
        case PadAction.right:
          actions.skipPressed(1);
        case PadAction.b:
          Navigator.of(context).pop();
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
    return Scaffold(
      body: PadListener(
        onAction: onAction,
        onRelease: onRelease,
        child: item == null
            ? Center(child: Text('Nothing played yet', style: text.titleLarge))
            : Padding(
                padding: const EdgeInsets.fromLTRB(32, 16, 32, 28),
                child: Column(
                  children: [
                    SizedBox(
                      height: 24,
                      child: ui.isPreview
                          ? null
                          : const Row(
                              children: [
                                Icon(
                                  Icons.graphic_eq_rounded,
                                  size: 20,
                                  color: Palette.accent,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'NOW PLAYING',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.5,
                                    color: Palette.accent,
                                  ),
                                ),
                              ],
                            ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Cover(item: item, size: 220),
                        const SizedBox(width: 28),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title,
                                style: text.headlineMedium,
                                maxLines: 2,
                              ),
                              const SizedBox(height: 12),
                              ...ui.isPreview
                                  ? _previewInfo(item, text)
                                  : _playingInfo(ui.player, text),
                              const SizedBox(height: 24),
                              Icon(
                                ui.player.playing && !ui.isPreview
                                    ? Icons.pause_circle_filled_rounded
                                    : Icons.play_circle_fill_rounded,
                                size: 88,
                                color: Palette.accent,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    if (!ui.isPreview) ProgressBar(state: ui.player),
                  ],
                ),
              ),
      ),
    );
  }

  static List<Widget> _playingInfo(PlayerState state, TextTheme text) => [
    Text(state.trackTitle, style: text.titleLarge),
    const SizedBox(height: 4),
    Text(
      '${state.trackIndex + 1} of ${state.trackCount}',
      style: text.bodyMedium,
    ),
  ];

  static List<Widget> _previewInfo(LibraryItem item, TextTheme text) =>
      item.startsFromBeginning
      ? [Text('Start from the beginning', style: text.titleLarge)]
      : [
          Text('Continue', style: text.bodyMedium),
          const SizedBox(height: 4),
          Text(
            // One-track items (often untagged files) need only the time.
            item.trackCount > 1
                ? '${item.resumeTrackTitle} · ${formatDuration(item.resumePosition)}'
                : 'at ${formatDuration(item.resumePosition)}',
            style: text.titleLarge,
          ),
        ];
}
