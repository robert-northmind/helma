import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/hold_repeat.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/themed_page.dart';
import '../../../l10n/app_localizations.dart';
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
  /// Holding left/right keeps stepping.
  late final _hold = HoldRepeat(
    stillMine: () => ModalRoute.of(context)?.isCurrent ?? true,
  );

  Shelf get _shelf => (kind: widget.kind, series: widget.series);

  void _step(PadAction a) {
    final LibraryActions actions = ref.read(
      libraryViewModelProvider(_shelf).notifier,
    );
    _hold.press(a, () => actions.moveSelection(a == PadAction.left ? -1 : 1));
  }

  @override
  void dispose() {
    _hold.cancel();
    super.dispose();
  }

  void _open(ShelfEntry entry) => context.go(switch (entry) {
    SeriesEntry(:final kind, :final name) => Routes.series(kind, name),
    // An album opens to its songs; a story to its page.
    ItemEntry(:final item) when item.kind == ItemKind.album => Routes.songs(
      item,
      inSeries: widget.series != null,
    ),
    ItemEntry(:final item) => Routes.item(
      item,
      inSeries: widget.series != null,
    ),
  });

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(libraryViewModelProvider(_shelf));
    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.left || PadAction.right:
          _step(a);
        case PadAction.a when state.selectedEntry != null:
          _open(state.selectedEntry!);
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
        onRelease: _hold.release,
        child: _body(state, HelmaStyle.of(context)),
      ),
    );
  }

  String _heading(AppLocalizations l10n) =>
      widget.series ??
      switch (widget.kind) {
        ItemKind.audiobook => l10n.stories,
        ItemKind.album => l10n.music,
      };

  Widget _body(LibraryUiState state, HelmaStyle style) {
    final entry = state.selectedEntry;
    if (entry == null) return _Empty(kind: widget.kind, style: style);
    final player = state.player;
    final loaded = state.selectedIsLoaded;
    final l10n = context.l10n;
    return style.shelf(
      ShelfView(
        kind: widget.kind,
        heading: _heading(l10n),
        carousel: CoverCarousel(
          entries: state.entries,
          selected: state.selected,
        ),
        title: entry.title,
        subtitle: switch (entry) {
          SeriesEntry() => episodesLabel(entry, l10n),
          ItemEntry() when loaded => player.trackTitle,
          ItemEntry(:final item) => tracksOf(item, l10n),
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
          ItemKind.audiobook => context.l10n.noStoriesYet,
          ItemKind.album => context.l10n.noMusicYet,
        }, style: style.title),
        const SizedBox(height: 10),
        // An icon for the arrow: the device's font may not have one.
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${context.l10n.addSome} ${context.l10n.settings}',
              ),
              for (final step in [
                context.l10n.parentMode,
                context.l10n.manageLibrary,
              ]) ...[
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
                TextSpan(text: step),
              ],
            ],
          ),
          style: style.body,
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}
