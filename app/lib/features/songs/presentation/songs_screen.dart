import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/input/hold_repeat.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/themed_page.dart';
import 'songs_view_model.dart';

/// An album's songs as a list: up/down (held: keeps going) picks one, A
/// plays it and opens its page; B goes back to the shelf.
class SongsScreen extends ConsumerStatefulWidget {
  const SongsScreen({super.key, required this.itemId});

  final String itemId;

  @override
  ConsumerState<SongsScreen> createState() => _SongsScreenState();
}

class _SongsScreenState extends ConsumerState<SongsScreen> {
  late final _hold = HoldRepeat(
    stillMine: () => ModalRoute.of(context)?.isCurrent ?? true,
  );
  final _scroll = ScrollController();
  final _rows = <int, GlobalKey>{};
  var _opening = false;

  @override
  void dispose() {
    _hold.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// Keeps the selected row in view, near the middle where it can be.
  void _reveal(int index, {bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _rows[index]?.currentContext;
      if (row == null || !mounted) return;
      Scrollable.ensureVisible(
        row,
        alignment: 0.5,
        duration: animate ? const Duration(milliseconds: 120) : Duration.zero,
      );
    });
  }

  Future<void> _play(SongsActions actions) async {
    if (_opening) return;
    final item = ref.read(songsViewModelProvider(widget.itemId)).item;
    if (item == null) return;
    _opening = true;
    try {
      await actions.playSelected();
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
      final inSeries = GoRouterState.of(context).pathParameters
          .containsKey('series');
      context.go(Routes.item(item, inSeries: inSeries, fromSongs: true));
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = songsViewModelProvider(widget.itemId);
    final state = ref.watch(provider);
    final SongsActions actions = ref.read(provider.notifier);
    ref.listen(provider.select((s) => s.selected), (_, i) => _reveal(i));
    // Opens on the song in the player (or where the album would go on).
    ref.listen(
      provider.select((s) => s.songs.hasValue),
      (_, loaded) => loaded ? _reveal(state.selected, animate: false) : null,
    );

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.up || PadAction.down:
          _hold.press(
            a,
            () => actions.moveSelection(a == PadAction.up ? -1 : 1),
          );
        case PadAction.a:
          _play(actions);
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

    final style = HelmaStyle.of(context);
    return ThemedPage(
      quiet: true,
      child: PadListener(
        onAction: onAction,
        onRelease: _hold.release,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                state.item?.title ?? '',
                style: style.screenTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 12),
              Expanded(child: _list(state, style)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(SongsUiState state, HelmaStyle style) => switch (state.songs) {
    AsyncValue(:final value?) => SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, song) in value.indexed)
            KeyedSubtree(
              key: _rows.putIfAbsent(i, GlobalKey.new),
              child: style.listRow(
                icon: i == state.loadedSong
                    ? (state.player.playing
                          ? Icons.volume_up_rounded
                          : Icons.pause_rounded)
                    : Icons.music_note_rounded,
                label: song.title,
                selected: i == state.selected,
                value: RowDetail(formatDuration(song.duration)),
              ),
            ),
        ],
      ),
    ),
    AsyncError() => Center(
      child: Text('The songs could not be read', style: style.body),
    ),
    _ => const SizedBox.shrink(),
  };
}
