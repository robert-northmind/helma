import 'package:flutter/material.dart';

import '../../features/home/presentation/home_screen.dart';
import '../../features/library/presentation/library_screen.dart';
import '../../features/now_playing/presentation/now_playing_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';

abstract final class Routes {
  static const home = '/home';
  static const library = '/library';
  static const nowPlaying = '/now-playing';
  static const settings = '/settings';
}

/// Instant screen changes: nothing to animate on the Pi.
Route<void> onGenerateRoute(RouteSettings settings) => PageRouteBuilder<void>(
  settings: settings,
  transitionDuration: Duration.zero,
  reverseTransitionDuration: Duration.zero,
  pageBuilder: (_, _, _) => switch (settings.name) {
    Routes.home => const HomeScreen(),
    Routes.library => const LibraryScreen(),
    Routes.nowPlaying => const NowPlayingScreen(),
    Routes.settings => const SettingsScreen(),
    _ => throw ArgumentError('unknown route ${settings.name}'),
  },
);

/// X button: show now playing on top of the current screen; B returns.
void openNowPlaying(BuildContext context) {
  if (ModalRoute.of(context)?.settings.name == Routes.nowPlaying) return;
  Navigator.of(context).pushNamed(Routes.nowPlaying);
}

/// Home (flag) button: go to the library from anywhere after the splash.
void goToLibrary(BuildContext context) {
  final nav = Navigator.of(context);
  var found = false;
  nav.popUntil((route) {
    if (route.settings.name == Routes.library) found = true;
    return found || route.settings.name == Routes.home || route.isFirst;
  });
  if (!found) nav.pushNamed(Routes.library);
}
