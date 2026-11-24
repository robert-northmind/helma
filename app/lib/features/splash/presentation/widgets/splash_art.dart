import 'package:flutter/material.dart';

import '../../../../core/theme/art/pixel.dart';
import '../../../../core/theme/looks/pocket.dart';

/// The splash picture: the Helma logo in pixel letters. Rendered once into
/// assets/splash.png by test/tools/render_splash_test.dart; the boot splash
/// (initramfs) and the splash screen both show that PNG, so the handover is
/// invisible. It is one picture for every look: the theme is only known
/// once the service answers.
class SplashArt extends StatelessWidget {
  const SplashArt({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: PocketStyle.ink,
    child: Center(
      child: PixelWord(
        'HELMA',
        color: PocketStyle.butter,
        shadow: PocketStyle.grape,
        cell: 12,
      ),
    ),
  );
}
