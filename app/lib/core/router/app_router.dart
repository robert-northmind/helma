import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/home/presentation/home_screen.dart';
import '../../features/library/presentation/library_screen.dart';
import '../../features/now_playing/presentation/now_playing_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/splash/presentation/splash_screen.dart';
import '../backend/backend_providers.dart';
import '../widgets/status_bar.dart';

/// Screen paths. The path is the back stack: B pops to its parent.
abstract final class Routes {
  static const splash = '/';
  static const home = '/home';
  static const library = '/home/library';
  static const settings = '/home/settings';
  static const nowPlaying = '/now-playing';
  static String item(String id) =>
      '/home/library/item/${Uri.encodeComponent(id)}';
}

/// Length of a screen change; tests set it to zero.
final screenTransitionProvider = Provider<Duration>(
  (_) => const Duration(milliseconds: 200),
);

final appRouterProvider = Provider<GoRouter>((ref) {
  final duration = ref.watch(screenTransitionProvider);

  /// Screens slide in from [from] (a fraction of the screen) and back out
  /// on B.
  GoRouterPageBuilder slide(
    Widget Function(GoRouterState) screen, {
    Offset from = const Offset(1, 0),
  }) =>
      (_, state) => CustomTransitionPage<void>(
        key: state.pageKey,
        child: _belowStatusBar(screen(state)),
        transitionDuration: duration,
        reverseTransitionDuration: duration,
        transitionsBuilder: (_, animation, _, child) => SlideTransition(
          position: animation.drive(
            Tween(
              begin: from,
              end: Offset.zero,
            ).chain(CurveTween(curve: Curves.easeOutCubic)),
          ),
          child: child,
        ),
      );

  final router = GoRouter(
    initialLocation: Routes.splash,
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(
        path: Routes.home,
        // Fades in over the splash.
        pageBuilder: (_, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          child: _belowStatusBar(const HomeScreen()),
          transitionDuration: duration,
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
        routes: [
          GoRoute(
            path: 'library',
            pageBuilder: slide((_) => const LibraryScreen()),
            routes: [
              GoRoute(
                path: 'item/:id',
                pageBuilder: slide(
                  (s) => NowPlayingScreen(itemId: s.pathParameters['id']),
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'settings',
            pageBuilder: slide((_) => const SettingsScreen()),
          ),
        ],
      ),
      GoRoute(
        path: Routes.nowPlaying,
        // A modal over any screen (X): up from the bottom, down on B.
        pageBuilder: slide(
          (_) => const NowPlayingScreen(),
          from: const Offset(0, 1),
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Every screen but the splash leaves room for the status bar.
Widget _belowStatusBar(Widget screen) => Padding(
  padding: const EdgeInsets.only(top: statusBarHeight),
  child: screen,
);

/// B: back to the previous screen.
void goBack(BuildContext context) {
  if (context.canPop()) context.pop();
}

/// X: show what is loaded in the player on top of the current screen; B
/// returns. Does nothing if that is already on screen.
void openNowPlaying(BuildContext context) {
  final state = GoRouterState.of(context);
  if (state.matchedLocation == Routes.nowPlaying) return;
  final shownItem = state.pathParameters['id'];
  if (shownItem != null) {
    final loaded = ProviderScope.containerOf(context)
        .read(playerStateProvider)
        .itemId;
    if (shownItem == loaded) return;
  }
  context.push(Routes.nowPlaying);
}

/// A on a cover: open its page. Opening it doesn't change playback.
void openItem(BuildContext context, String itemId) =>
    context.go(Routes.item(itemId));

/// Home (flag): the library, with home under it.
void goToLibrary(BuildContext context) => context.go(Routes.library);
