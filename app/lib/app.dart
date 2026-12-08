import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/backend/backend_providers.dart';
import 'core/l10n/language.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/play_notice.dart';
import 'core/widgets/status_bar.dart';
import 'features/splash/domain/app_ready_provider.dart';
import 'l10n/app_localizations.dart';

/// Root widget; expects a `ProviderScope` above it.
class GpiApp extends ConsumerWidget {
  const GpiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'Helma',
    debugShowCheckedModeBanner: false,
    theme: ref.watch(materialThemeProvider),
    // The language picked under Settings, not the system's.
    locale: ref.watch(currentLanguageProvider).locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    // Looks switch at once: nothing to blend between them.
    themeAnimationStyle: AnimationStyle.noAnimation,
    // Lay out at the panel's 640×480 and scale to the window, so the Mac
    // window and any flutter-pi pixel ratio show the same picture.
    builder: (context, child) => ColoredBox(
      color: Colors.black,
      child: _Sleep(
        child: FittedBox(
          child: SizedBox.fromSize(
            size: screenSize,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(size: screenSize),
              child: _WithStatusBar(child: child!),
            ),
          ),
        ),
      ),
    ),
    routerConfig: ref.watch(appRouterProvider),
  );
}

/// The status bar over every screen but the splash, which stays until the
/// app is ready.
class _WithStatusBar extends ConsumerWidget {
  const _WithStatusBar({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ready = ref.watch(appReadyProvider).hasValue;
    final route = ref.watch(appRouterProvider).routerDelegate;
    return Stack(
      children: [
        child,
        if (ready)
          const Positioned.fill(child: IgnorePointer(child: PlayNotice())),
        if (ready)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            // Not over the learning games, the first-start setup, Time's
            // up and an update installing, which use the whole screen.
            child: ListenableBuilder(
              listenable: route,
              builder: (_, _) {
                final path = route.currentConfiguration.uri.path;
                return Routes.isLearn(path) ||
                        path == Routes.welcome ||
                        path == Routes.timeUp ||
                        path == Routes.updating
                    ? const SizedBox()
                    : const StatusBar();
              },
            ),
          ),
      ],
    );
  }
}

/// While the screen sleeps, shows black and stops animations and the
/// progress tick, so nothing redraws. Screens keep their state.
class _Sleep extends ConsumerWidget {
  const _Sleep({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(screenOnProvider);
    return TickerMode(
      enabled: on,
      child: Offstage(offstage: !on, child: child),
    );
  }
}
