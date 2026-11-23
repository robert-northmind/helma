import 'package:flutter/material.dart';

import 'backend/backend.dart';
import 'backend/models.dart';
import 'screens/home.dart';
import 'screens/library.dart';
import 'screens/now_playing.dart';
import 'screens/settings.dart';
import 'screens/splash.dart';
import 'ui/theme.dart';

abstract final class Routes {
  static const home = '/home';
  static const library = '/library';
  static const nowPlaying = '/now-playing';
  static const settings = '/settings';
}

/// App-wide objects shared by the screens.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.backend,
    required this.library,
    required this.librarySelection,
    required super.child,
  });

  final PlayerBackend backend;

  /// Filled by the splash screen before the home screen shows.
  final ValueNotifier<List<LibraryItem>> library;

  /// Selected cover, kept while moving between screens.
  final ValueNotifier<int> librarySelection;

  static AppScope of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope oldWidget) => backend != oldWidget.backend;
}

class GpiApp extends StatefulWidget {
  const GpiApp({super.key, required this.backend, this.splashTime});

  final PlayerBackend backend;
  final Duration? splashTime;

  @override
  State<GpiApp> createState() => _GpiAppState();
}

class _GpiAppState extends State<GpiApp> {
  final _library = ValueNotifier<List<LibraryItem>>(const []);
  final _selection = ValueNotifier<int>(0);

  @override
  void dispose() {
    _library.dispose();
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    backend: widget.backend,
    library: _library,
    librarySelection: _selection,
    child: MaterialApp(
      title: 'GPi Player',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // Lay out at the panel's 640×480 and scale to the window, so the Mac
      // window and any flutter-pi pixel ratio show the same picture.
      builder: (context, child) => ColoredBox(
        color: Colors.black,
        child: FittedBox(
          child: SizedBox.fromSize(
            size: screenSize,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(size: screenSize),
              child: child!,
            ),
          ),
        ),
      ),
      home: SplashScreen(
        minTime: widget.splashTime ?? const Duration(milliseconds: 1200),
      ),
      onGenerateRoute: (settings) => PageRouteBuilder<void>(
        settings: settings,
        // Instant screen changes: nothing to animate on the Pi.
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => switch (settings.name) {
          Routes.home => const HomeScreen(),
          Routes.library => const LibraryScreen(),
          Routes.nowPlaying => const NowPlayingScreen(),
          Routes.settings => const SettingsScreen(),
          _ => throw ArgumentError('unknown route ${settings.name}'),
        },
      ),
    ),
  );
}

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
