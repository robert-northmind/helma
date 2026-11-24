import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/themed_page.dart';
import '../domain/shelf.dart';
import 'library_view_model.dart';
import 'widgets/cover_carousel.dart';

/// A shelf as a cover flow: one big cover at a time, neighbours turned
/// towards it. Holding left/right keeps stepping. The top of a [kind]'s
/// shelf mixes its series with the items that have none; with [series],
/// the episodes of that one. A opens a series, or an item's page.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key, required this.kind, this.series});

  final ItemKind kind;
  final String? series;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  /// Held left/right repeats after [_holdAfter], every [_repeatEvery].
  static const _holdAfter = Duration(milliseconds: 350);
  static const _repeatEvery = Duration(milliseconds: 150);

  Timer? _repeat;
  PadAction? _held;

  Shelf get _shelf => (kind: widget.kind, series: widget.series);

  void _step(PadAction a) {
    final LibraryActions actions = ref.read(
      libraryViewModelProvider(_shelf).notifier,
    );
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

  void _open(ShelfEntry entry) => context.go(switch (entry) {
    SeriesEntry(:final kind, :final name) => Routes.series(kind, name),
    ItemEntry(:final item) => Routes.item(
      item,
      inSeries: widget.series != null,
    ),
  });

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(libraryViewModelProvider(_shelf));
    final LibraryActions actions = ref.read(
      libraryViewModelProvider(_shelf).notifier,
    );
    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.left || PadAction.right:
          _step(a);
        case PadAction.a when state.selectedEntry != null:
          _open(state.selectedEntry!);
        case PadAction.start:
          actions.togglePause();
        case PadAction.b:
          goBack(context);
        case PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    return ThemedPage(
      child: PadListener(
        onAction: onAction,
        onRelease: _release,
        child: _body(state, HelmaStyle.of(context)),
      ),
    );
  }

  String get _heading =>
      widget.series ??
      switch (widget.kind) {
        ItemKind.audiobook => 'Stories',
        ItemKind.album => 'Music',
      };

  Widget _body(LibraryUiState state, HelmaStyle style) {
    final entry = state.selectedEntry;
    if (entry == null) return _Empty(kind: widget.kind, style: style);
    final player = state.player;
    final loaded = state.selectedIsLoaded;
    return style.shelf(
      ShelfView(
        kind: widget.kind,
        heading: _heading,
        carousel: CoverCarousel(
          entries: state.entries,
          selected: state.selected,
        ),
        title: entry.title,
        subtitle: switch (entry) {
          SeriesEntry() => episodesLabel(entry),
          ItemEntry() when loaded => player.trackTitle,
          ItemEntry(:final item) => tracksOf(item),
        },
        loaded: loaded,
        playing: player.playing,
        count: state.entries.length,
        selected: state.selected,
      ),
    );
  }
}

/// An empty shelf: says so and points to where to add some.
class _Empty extends StatelessWidget {
  const _Empty({required this.kind, required this.style});
  final ItemKind kind;
  final HelmaStyle style;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(switch (kind) {
          ItemKind.audiobook => 'No stories yet',
          ItemKind.album => 'No music yet',
        }, style: style.title),
        const SizedBox(height: 10),
        // An icon for the arrow: the device's font may not have one.
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Add some: Settings'),
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    size: 18,
                    color: style.dim,
                  ),
                ),
              ),
              const TextSpan(text: 'Manage library'),
            ],
          ),
          style: style.body,
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}
