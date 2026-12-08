import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:faro/faro.dart';
import 'package:go_router/go_router.dart';

import '../../features/bluetooth/presentation/bluetooth_screen.dart';
import '../../features/device_info/presentation/device_info_screen.dart';
import '../../features/manage_library/presentation/manage_library_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/learn/domain/games.dart';
import '../../features/listen_timer/presentation/time_up_screen.dart';
import '../../features/listen_timer/presentation/timer_screen.dart';
import '../../features/learn/presentation/clock_set_screen.dart';
import '../../features/learn/presentation/learn_menu_screen.dart';
import '../../features/learn/presentation/learn_progress_screen.dart';
import '../../features/learn/presentation/number_track_screen.dart';
import '../../features/learn/presentation/quiz_screen.dart';
import '../../features/library/presentation/library_screen.dart';
import '../../features/now_playing/presentation/now_playing_screen.dart';
import '../../features/save_spotify/presentation/save_spotify_screen.dart';
import '../../features/parent_mode/domain/parent_lock.dart';
import '../../features/time_zone/presentation/time_zone_screen.dart';
import '../../features/update/domain/update_status.dart';
import '../../features/update/presentation/update_screen.dart';
import '../../features/update/presentation/updating_screen.dart';
import '../../features/parent_mode/presentation/max_volume_screen.dart';
import '../../features/parent_mode/presentation/parent_mode_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/songs/presentation/songs_screen.dart';
import '../../features/splash/presentation/splash_screen.dart';
import '../../features/welcome/domain/setup_done.dart';
import '../../features/welcome/presentation/welcome_screen.dart';
import '../../features/wifi/presentation/add_network_screen.dart';
import '../../features/wifi/presentation/wifi_screen.dart';
import '../backend/backend_providers.dart';
import '../backend/models.dart';
import '../telemetry/faro_setup.dart';
import '../widgets/status_bar.dart';

/// Screen paths. The path is the back stack: B pops to its parent.
abstract final class Routes {
  static const splash = '/';
  static const home = '/home';
  static const stories = '/home/stories';
  static const music = '/home/music';
  static const learn = '/home/learn';

  /// One of the learning games, over the Learn screen.
  static String learnGame(LearnGame game) => '$learn/${game.path}';

  /// The learning games cover the status bar.
  static bool isLearn(String path) =>
      path == learn || path.startsWith('$learn/');
  static const settings = '/home/settings';
  static const parentMode = '/home/settings/parent';
  static const manageLibrary = '/home/settings/parent/manage-library';
  static const changePin = '/home/settings/parent/change-pin';
  static const wifi = '/home/settings/parent/wifi';
  static const bluetooth = '/home/settings/parent/bluetooth';
  static const learning = '/home/settings/parent/learning';
  static const maxVolume = '/home/settings/parent/max-volume';
  static const timer = '/home/settings/parent/timer';
  static const update = '/home/settings/parent/update';
  static const timeZone = '/home/settings/parent/time-zone';

  /// The first-start setup: every screen leads here until it is done.
  static const welcome = '/welcome';

  /// The Wi-Fi list (and Add network over it), from the setup.
  static const welcomeWifi = '/welcome/wifi';

  /// The setup's own steps use the whole screen; its Wi-Fi list doesn't.
  static bool isWelcome(String path) =>
      path == welcome || path.startsWith('$welcome/');

  /// The listening timer ran out: over everything until dismissed, or
  /// while Helma is locked.
  static const timeUp = '/time-up';

  /// An update installs, or has ended and nobody has seen how: over
  /// everything until it is done and A said OK.
  static const updating = '/updating';

  /// Add network nearby [ssid] from a phone, over the Wi-Fi list at
  /// [list] (Parent mode's, or the setup's).
  static String addNetwork(String ssid, {String list = wifi}) =>
      '$list/add?ssid=${Uri.encodeQueryComponent(ssid)}';
  static const deviceInfo = '/home/settings/device-info';
  static const nowPlaying = '/now-playing';

  /// Save what Spotify plays, pushed over now playing.
  static const saveSpotify = '/save-spotify';

  /// The top of a kind's shelf.
  static String library(ItemKind kind) => switch (kind) {
    ItemKind.audiobook => stories,
    ItemKind.album => music,
  };

  /// The episodes of a series.
  static String series(ItemKind kind, String name) =>
      '${library(kind)}/series/${Uri.encodeComponent(name)}';

  /// A cover's page, over the shelf it was opened from: its series', or
  /// the top of its kind's. [fromSongs]: over the album's song list.
  static String item(
    LibraryItem item, {
    bool inSeries = false,
    bool fromSongs = false,
  }) {
    final under = fromSongs
        ? songs(item, inSeries: inSeries)
        : _shelfOf(item, inSeries: inSeries);
    return '$under/item/${Uri.encodeComponent(item.id)}';
  }

  /// An album's song list, over the shelf it was opened from.
  static String songs(LibraryItem item, {bool inSeries = false}) =>
      '${_shelfOf(item, inSeries: inSeries)}/songs/'
      '${Uri.encodeComponent(item.id)}';

  static String _shelfOf(LibraryItem item, {required bool inSeries}) {
    final series = inSeries ? item.series : null;
    return series == null
        ? library(item.kind)
        : Routes.series(item.kind, series);
  }

  /// Where the Home button goes: the shelf of what is loaded in the player
  /// ([loaded]), stories when nothing is.
  static String homeButton(LibraryItem? loaded) =>
      library(loaded?.kind ?? ItemKind.audiobook);
}

/// Length of a screen change; tests set it to zero.
final screenTransitionProvider = Provider<Duration>(
  (_) => const Duration(milliseconds: 200),
);

final appRouterProvider = Provider<GoRouter>((ref) {
  final duration = ref.watch(screenTransitionProvider);

  /// Screens slide in from [from] (a fraction of the screen) and back out
  /// on B. [full]: the screen also takes the status bar's room.
  GoRouterPageBuilder slide(
    Widget Function(GoRouterState) screen, {
    Offset from = const Offset(1, 0),
    bool full = false,
  }) =>
      (_, state) => CustomTransitionPage<void>(
        key: state.pageKey,
        name: state.fullPath,
        child: full ? screen(state) : _belowStatusBar(screen(state)),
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

  /// A cover's page, under the shelf it was opened from.
  GoRoute item() => GoRoute(
    path: 'item/:id',
    pageBuilder: slide((s) => NowPlayingScreen(itemId: s.pathParameters['id'])),
  );

  /// An album's song list; a picked song plays on its page above it. (Not
  /// `:id`, which [openNowPlaying] reads as a page of the loaded item.)
  GoRoute songs() => GoRoute(
    path: 'songs/:album',
    pageBuilder: slide((s) => SongsScreen(itemId: s.pathParameters['album']!)),
    routes: [item()],
  );

  /// A kind's shelf: its top, and under it each series.
  GoRoute shelf(String path, ItemKind kind) => GoRoute(
    path: path,
    pageBuilder: slide((_) => LibraryScreen(kind: kind)),
    routes: [
      item(),
      songs(),
      GoRoute(
        path: 'series/:series',
        pageBuilder: slide(
          (s) => LibraryScreen(kind: kind, series: s.pathParameters['series']),
        ),
        routes: [item(), songs()],
      ),
    ],
  );

  // Parent mode's screens need it open; when it locks (the screen slept)
  // they go back to its PIN.
  final lockChanges = ValueNotifier(0);
  ref.listen(parentLockProvider, (_, _) => lockChanges.value++);
  ref.onDispose(lockChanges.dispose);
  String? needsParent(BuildContext _, GoRouterState _) =>
      ref.read(parentLockProvider) == null ? Routes.parentMode : null;

  // The listening timer ran out: its screen covers every other one (not
  // the splash, which goes on to it) and gives way to the screen it
  // covered.
  final timerChanges = ValueNotifier(0);
  ref.listen(
    listenTimerProvider.select((t) => t.blocks),
    (_, _) => timerChanges.value++,
  );
  ref.onDispose(timerChanges.dispose);
  // An update installs, or its result waits to be seen: the same, with
  // its own screen. Time's up comes first: a locked Helma stays locked.
  final updateChanges = ValueNotifier(0);
  ref.listen(
    updateStatusProvider.select((u) => u?.covers ?? false),
    (_, _) => updateChanges.value++,
  );
  ref.onDispose(updateChanges.dispose);
  String? covered;
  String? cover(BuildContext _, GoRouterState state) {
    final path = state.matchedLocation;
    if (path == Routes.splash) return null;
    final shown = path == Routes.timeUp || path == Routes.updating;
    final want = ref.read(listenTimerProvider).blocks
        ? Routes.timeUp
        : (ref.read(updateStatusProvider)?.covers ?? false)
        ? Routes.updating
        : null;
    if (want != null) {
      if (path == want) return null;
      if (!shown) {
        // Not Parent mode's screens, which lock on the way.
        covered = path.startsWith(Routes.parentMode)
            ? Routes.home
            : state.uri.toString();
      }
      return want;
    }
    if (!shown) return null;
    final back = covered ?? Routes.home;
    covered = null;
    return back;
  }

  // A fresh device stays on Welcome until its setup is done; a device
  // that is set up has nothing there.
  final setupChanges = ValueNotifier(0);
  ref.listen(setupDoneProvider, (_, _) => setupChanges.value++);
  ref.onDispose(setupChanges.dispose);
  String? redirect(BuildContext context, GoRouterState state) {
    final covering = cover(context, state);
    if (covering != null) return covering;
    final path = state.matchedLocation;
    final done = ref.read(setupDoneProvider).value;
    if (done == null ||
        path == Routes.splash ||
        path == Routes.timeUp ||
        path == Routes.updating) {
      return null;
    }
    if (!done) return Routes.isWelcome(path) ? null : Routes.welcome;
    return Routes.isWelcome(path) ? Routes.home : null;
  }

  // Pages are named by their path template (`/home/stories/item/:id`), so
  // telemetry sees screens without item ids.
  final router = GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: Listenable.merge([
      lockChanges,
      timerChanges,
      updateChanges,
      setupChanges,
    ]),
    redirect: redirect,
    observers: [if (faroCollectorUrl != null) FaroNavigationObserver()],
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(
        path: Routes.home,
        // Fades in over the splash.
        pageBuilder: (_, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          name: state.fullPath,
          child: _belowStatusBar(const HomeScreen()),
          transitionDuration: duration,
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
        routes: [
          shelf('stories', ItemKind.audiobook),
          shelf('music', ItemKind.album),
          // The learning games use the whole screen, in their own look.
          GoRoute(
            path: 'learn',
            pageBuilder: slide((_) => const LearnMenuScreen(), full: true),
            routes: [
              for (final game in LearnGame.values)
                GoRoute(
                  path: game.path,
                  pageBuilder: slide(
                    (_) => switch (game) {
                      LearnGame.track => const NumberTrackScreen(),
                      LearnGame.set => const ClockSetScreen(),
                      _ => QuizScreen(game: game),
                    },
                    full: true,
                  ),
                ),
            ],
          ),
          GoRoute(
            path: 'settings',
            pageBuilder: slide((_) => const SettingsScreen()),
            routes: [
              GoRoute(
                path: 'parent',
                pageBuilder: slide((_) => const ParentModeScreen()),
                routes: [
                  GoRoute(
                    path: 'manage-library',
                    redirect: needsParent,
                    pageBuilder: slide((_) => const ManageLibraryScreen()),
                  ),
                  GoRoute(
                    path: 'learning',
                    redirect: needsParent,
                    pageBuilder: slide((_) => const LearnProgressScreen()),
                  ),
                  GoRoute(
                    path: 'wifi',
                    redirect: needsParent,
                    pageBuilder: slide((_) => const WifiScreen()),
                    routes: [
                      GoRoute(
                        path: 'add',
                        redirect: needsParent,
                        pageBuilder: slide(
                          (s) => AddNetworkScreen(
                            ssid: s.uri.queryParameters['ssid'] ?? '',
                          ),
                        ),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'bluetooth',
                    redirect: needsParent,
                    pageBuilder: slide((_) => const BluetoothScreen()),
                  ),
                  GoRoute(
                    path: 'timer',
                    redirect: needsParent,
                    pageBuilder: slide((_) => const TimerScreen()),
                  ),
                  GoRoute(
                    path: 'max-volume',
                    redirect: needsParent,
                    pageBuilder: slide((_) => const MaxVolumeScreen()),
                  ),
                  GoRoute(
                    path: 'time-zone',
                    redirect: needsParent,
                    pageBuilder: slide((_) => const TimeZoneScreen()),
                  ),
                  GoRoute(
                    path: 'update',
                    redirect: needsParent,
                    pageBuilder: slide((_) => const UpdateScreen()),
                  ),
                  GoRoute(
                    path: 'change-pin',
                    redirect: needsParent,
                    pageBuilder: slide((_) => const ChangePinScreen()),
                  ),
                ],
              ),
              GoRoute(
                path: 'device-info',
                pageBuilder: slide((_) => const DeviceInfoScreen()),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: Routes.welcome,
        // Fades in over the splash, like the home screen.
        pageBuilder: (_, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          name: state.fullPath,
          child: const WelcomeScreen(),
          transitionDuration: duration,
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
        routes: [
          GoRoute(
            path: 'wifi',
            pageBuilder: slide((_) => const WifiScreen()),
            routes: [
              GoRoute(
                path: 'add',
                pageBuilder: slide(
                  (s) => AddNetworkScreen(
                    ssid: s.uri.queryParameters['ssid'] ?? '',
                  ),
                ),
              ),
            ],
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
      GoRoute(
        path: Routes.timeUp,
        pageBuilder: slide(
          (_) => const TimeUpScreen(),
          from: const Offset(0, 1),
          full: true,
        ),
      ),
      GoRoute(
        path: Routes.updating,
        pageBuilder: slide(
          (_) => const UpdatingScreen(),
          from: const Offset(0, 1),
          full: true,
        ),
      ),
      GoRoute(
        path: Routes.saveSpotify,
        pageBuilder: slide((_) => const SaveSpotifyScreen()),
      ),
    ],
  );
  // Leaving Parent mode (B, Home, Start, X) locks it.
  void lockOutside() {
    final path = router.routerDelegate.currentConfiguration.uri.path;
    if (path == Routes.parentMode || path.startsWith('${Routes.parentMode}/')) {
      return;
    }
    // Not while the router notifies (it may be building).
    if (ref.read(parentLockProvider) != null) {
      Future.microtask(() => ref.read(parentLockProvider.notifier).lock());
    }
  }

  // A phone starts something on the device that isn't on a shelf: show now
  // playing, once per album or playlist, so it can be seen and saved.
  String? castShown;
  ref.listen(spotifyProvider, (_, next) {
    final cast = next.value?.playing;
    if (cast == null || cast.itemId != null) {
      if (next.hasValue) castShown = null;
      return;
    }
    if (!cast.playing || cast.uri == castShown) return;
    castShown = cast.uri;
    final path = router.routerDelegate.currentConfiguration.uri.path;
    if (path == Routes.splash ||
        path == Routes.nowPlaying ||
        path == Routes.saveSpotify) {
      return;
    }
    router.push(Routes.nowPlaying);
  });

  router.routerDelegate.addListener(lockOutside);
  ref.onDispose(() {
    router.routerDelegate.removeListener(lockOutside);
    router.dispose();
  });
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

/// Start: the home screen (Stories, Music, Learn, Settings), from anywhere.
void goHome(BuildContext context) => context.go(Routes.home);

/// Home (flag): the shelf of what is loaded in the player, else stories,
/// with home under it.
void goToLibrary(BuildContext context) {
  final loaded = ProviderScope.containerOf(context).read(loadedItemProvider);
  context.go(Routes.homeButton(loaded));
}
