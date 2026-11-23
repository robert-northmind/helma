import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/input/pad_listener.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import 'home_view_model.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(homeViewModelProvider);
    final HomeActions actions = ref.read(homeViewModelProvider.notifier);

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.left:
          actions.moveSelection(-1);
        case PadAction.right:
          actions.moveSelection(1);
        case PadAction.a:
          context.go(state.selectedTile.route);
        case PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    return Scaffold(
      body: PadListener(
        onAction: onAction,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, tile) in state.tiles.indexed) ...[
                if (i > 0) const SizedBox(width: 32),
                _Tile(
                  label: tile.label,
                  icon: tile.icon,
                  selected: i == state.selected,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.icon,
    required this.selected,
  });
  final String label;
  final IconData icon;
  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    width: 240,
    height: 240,
    decoration: BoxDecoration(
      color: Palette.surface,
      borderRadius: BorderRadius.circular(28),
      border: Border.all(
        color: selected ? Palette.accent : Colors.transparent,
        width: 6,
      ),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 110, color: selected ? Palette.accent : Palette.dim),
        const SizedBox(height: 12),
        Text(label, style: Theme.of(context).textTheme.headlineMedium),
      ],
    ),
  );
}
