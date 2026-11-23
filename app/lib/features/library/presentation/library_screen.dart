import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import 'library_view_model.dart';
import 'widgets/cover_carousel.dart';

/// Cover flow: one big cover at a time, neighbours turned towards it.
/// Holding left/right keeps stepping.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  /// Held left/right repeats after [_holdAfter], every [_repeatEvery].
  static const _holdAfter = Duration(milliseconds: 350);
  static const _repeatEvery = Duration(milliseconds: 150);

  Timer? _repeat;
  PadAction? _held;

  void _step(PadAction a) {
    final LibraryActions actions = ref.read(libraryViewModelProvider.notifier);
    final delta = a == PadAction.left ? -1 : 1;
    actions.moveSelection(delta);
    _repeat?.cancel();
    _held = a;
    _repeat = Timer(_holdAfter, () {
      _repeat = Timer.periodic(_repeatEvery, (t) {
        // The release goes to another screen if one opened meanwhile.
        if (ModalRoute.of(context)?.isCurrent ?? true) {
          actions.moveSelection(delta);
        } else {
          t.cancel();
        }
      });
    });
  }

  void _release(PadAction a) {
    if (a != _held) return;
    _repeat?.cancel();
    _held = null;
  }

  @override
  void dispose() {
    _repeat?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(libraryViewModelProvider);
    final LibraryActions actions = ref.read(libraryViewModelProvider.notifier);
    final text = Theme.of(context).textTheme;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.left || PadAction.right:
          _step(a);
        case PadAction.a when state.selectedItem != null:
          openItem(context, state.selectedItem!.id);
        case PadAction.start:
          actions.togglePause();
        case PadAction.b:
          goBack(context);
        case PadAction.home:
          break; // Already here.
        default:
          return false;
      }
      return true;
    }

    return Scaffold(
      body: PadListener(
        onAction: onAction,
        onRelease: _release,
        child: _body(state, text),
      ),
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
          width: double.infinity,
          child: CoverCarousel(items: items, selected: i),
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
        CarouselDots(count: n, selected: i),
        const SizedBox(height: 18),
      ],
    );
  }

  static String _count(LibraryItem item) => switch (item.kind) {
    ItemKind.album => '${item.trackCount} songs',
    ItemKind.audiobook => '${item.trackCount} chapters',
  };
}
