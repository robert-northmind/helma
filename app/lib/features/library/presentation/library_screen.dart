import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/cover.dart';
import 'library_view_model.dart';

/// One big cover at a time, neighbours peeking at the sides.
class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(libraryViewModelProvider);
    final LibraryActions actions = ref.read(libraryViewModelProvider.notifier);
    final text = Theme.of(context).textTheme;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.left:
          actions.moveSelection(-1);
        case PadAction.right:
          actions.moveSelection(1);
        case PadAction.a when state.selectedItem != null:
          actions.playSelected();
          Navigator.of(context).pushNamed(Routes.nowPlaying);
        case PadAction.start:
          actions.togglePause();
        case PadAction.b:
          Navigator.of(context).pop();
        case PadAction.home:
          break; // Already here.
        default:
          return false;
      }
      return true;
    }

    return Scaffold(
      body: PadListener(onAction: onAction, child: _body(state, text)),
    );
  }

  Widget _body(LibraryUiState state, TextTheme text) {
    final item = state.selectedItem;
    if (item == null) {
      return Center(child: Text('No music yet', style: text.titleLarge));
    }
    final items = state.items;
    final n = items.length;
    final i = state.selected;
    final player = state.player;
    return Column(
      children: [
        const SizedBox(height: 40),
        SizedBox(
          height: 260,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (n > 1) ...[
                Positioned(
                  left: -60,
                  child: _Side(item: items[(i - 1 + n) % n]),
                ),
                Positioned(right: -60, child: _Side(item: items[(i + 1) % n])),
              ],
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: Palette.accent, width: 6),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Cover(item: item, size: 240),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          item.title,
          style: text.headlineMedium,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (state.selectedIsLoaded) ...[
              Icon(
                player.playing ? Icons.volume_up_rounded : Icons.pause_rounded,
                color: Palette.accent,
                size: 22,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              state.selectedIsLoaded ? player.trackTitle : _count(item),
              style: text.titleMedium,
            ),
          ],
        ),
        const Spacer(),
        _Dots(count: n, selected: i),
        const SizedBox(height: 18),
      ],
    );
  }

  static String _count(LibraryItem item) => switch (item.kind) {
    ItemKind.album => '${item.trackCount} songs',
    ItemKind.audiobook => '${item.trackCount} chapters',
  };
}

class _Side extends StatelessWidget {
  const _Side({required this.item});
  final LibraryItem item;

  @override
  Widget build(BuildContext context) =>
      Opacity(opacity: 0.45, child: Cover(item: item, size: 170));
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.selected});
  final int count;
  final int selected;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < count; i++)
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: i == selected ? 22 : 10,
          height: 10,
          decoration: BoxDecoration(
            color: i == selected ? Palette.accent : Palette.surface,
            borderRadius: BorderRadius.circular(5),
          ),
        ),
    ],
  );
}
