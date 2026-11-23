import 'package:flutter/material.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/splash/presentation/splash_screen.dart';

/// Root widget; expects a `ProviderScope` above it.
class GpiApp extends StatelessWidget {
  const GpiApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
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
    home: const SplashScreen(),
    onGenerateRoute: onGenerateRoute,
  );
}
