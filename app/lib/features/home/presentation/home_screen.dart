import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/themed_page.dart';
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
        case PadAction.up:
          actions.moveSelection(-2);
        case PadAction.down:
          actions.moveSelection(2);
        case PadAction.a:
          context.go(state.selectedTile.route);
        case PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    final style = HelmaStyle.of(context);
    final l10n = context.l10n;
    return ThemedPage(
      child: PadListener(
        onAction: onAction,
        child: style.home([
          for (final t in state.tiles)
            (
              t.kind,
              switch (t.kind) {
                HomeTileKind.stories => l10n.stories,
                HomeTileKind.music => l10n.music,
                HomeTileKind.learn => l10n.learn,
                HomeTileKind.settings => l10n.settings,
              },
            ),
        ], state.selected),
      ),
    );
  }
}
