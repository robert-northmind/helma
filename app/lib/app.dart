import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
    routerConfig: ref.watch(appRouterProvider),
  );
}
