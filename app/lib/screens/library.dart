import 'package:flutter/material.dart';

import '../app.dart';
import '../backend/models.dart';
import '../ui/cover.dart';
import '../ui/input.dart';
import '../ui/theme.dart';

/// One big cover at a time, neighbours peeking at the sides.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  late final AppScope _scope = AppScope.of(context);
  List<LibraryItem> get _items => _scope.library.value;

  bool _onAction(PadAction a) {
    final sel = _scope.librarySelection;
    final n = _items.length;
    switch (a) {
      case PadAction.left when n > 0:
        sel.value = (sel.value - 1 + n) % n;
      case PadAction.right when n > 0:
        sel.value = (sel.value + 1) % n;
      case PadAction.a when n > 0:
        _scope.backend.play(_items[sel.value].id);
        Navigator.of(context).pushNamed(Routes.nowPlaying);
      case PadAction.start:
        _scope.backend.togglePause();
      case PadAction.b:
        Navigator.of(context).pop();
      case PadAction.home:
        break; // Already here.
      default:
        return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: PadListener(
        onAction: _onAction,
        child: ListenableBuilder(
          listenable: Listenable.merge([
            _scope.librarySelection,
            _scope.backend.state,
          ]),
          builder: (context, _) {
            if (_items.isEmpty) {
              return Center(
                child: Text('No music yet', style: text.titleLarge),
              );
            }
            final n = _items.length;
            final i = _scope.librarySelection.value.clamp(0, n - 1);
            final item = _items[i];
            final player = _scope.backend.state.value;
            final loaded = player.itemId == item.id;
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
                          child: _Side(item: _items[(i - 1 + n) % n]),
                        ),
                        Positioned(
                          right: -60,
                          child: _Side(item: _items[(i + 1) % n]),
                        ),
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
                    if (loaded) ...[
                      Icon(
                        player.playing
                            ? Icons.volume_up_rounded
                            : Icons.pause_rounded,
                        color: Palette.accent,
                        size: 22,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      loaded ? player.trackTitle : _count(item),
                      style: text.titleMedium,
                    ),
                  ],
                ),
                const Spacer(),
                _Dots(count: n, selected: i),
                const SizedBox(height: 18),
              ],
            );
          },
        ),
      ),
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
