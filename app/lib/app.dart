import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/backend/backend_providers.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

/// Root widget; expects a `ProviderScope` above it.
class GpiApp extends ConsumerWidget {
  const GpiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'GPi Player',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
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
              child: child!,
            ),
          ),
        ),
      ),
    ),
    routerConfig: ref.watch(appRouterProvider),
  );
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
