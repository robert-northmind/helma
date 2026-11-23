import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/input/pad_listener.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/cover.dart';
import 'now_playing_view_model.dart';
import 'widgets/progress_bar.dart';

class NowPlayingScreen extends ConsumerWidget {
  const NowPlayingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ui = ref.watch(nowPlayingViewModelProvider);
    final NowPlayingActions actions = ref.read(
      nowPlayingViewModelProvider.notifier,
    );
    final text = Theme.of(context).textTheme;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.a || PadAction.start:
          actions.togglePause();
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

    return Scaffold(
      body: PadListener(
        onAction: onAction,
        onRelease: onRelease,
        child: Builder(
          builder: (context) {
            final item = ui.item;
            final state = ui.player;
            if (item == null) {
              return Center(
                child: Text('Nothing played yet', style: text.titleLarge),
              );
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(32, 40, 32, 28),
              child: Column(
                children: [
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
                            Text(state.trackTitle, style: text.titleLarge),
                            const SizedBox(height: 4),
                            Text(
                              '${state.trackIndex + 1} of ${state.trackCount}',
                              style: text.bodyMedium,
                            ),
                            const SizedBox(height: 24),
                            Icon(
                              state.playing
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
                  ProgressBar(state: state),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
