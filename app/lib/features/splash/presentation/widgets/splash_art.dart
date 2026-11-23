import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// The splash picture. Rendered once into assets/splash.png by
/// test/tools/render_splash_test.dart; the boot splash (initramfs) and the
/// splash screen both show that PNG, so the handover is invisible.
class SplashArt extends StatelessWidget {
  const SplashArt({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Palette.background,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.headphones_rounded,
            size: 120,
            color: Palette.accent,
          ),
          const SizedBox(height: 16),
          Text('GPi Player', style: Theme.of(context).textTheme.headlineMedium),
        ],
      ),
    ),
  );
}
