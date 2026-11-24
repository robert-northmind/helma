import 'package:flutter/material.dart';

import '../../../../core/theme/look.dart';

/// The splash picture of a [look]: its backdrop with its Helma wordmark.
/// Rendered once per look into `assets/splash/<id>.png` by
/// test/tools/render_splash_test.dart; the boot splash (initramfs) and the
/// splash screen both show the PNG of the last look, so the handover is
/// invisible.
class SplashArt extends StatelessWidget {
  const SplashArt(this.look, {super.key});
  final Look look;

  @override
  Widget build(BuildContext context) {
    final style = look.style;
    return Material(
      color: style.background,
      child: Stack(
        fit: StackFit.expand,
        children: [
          style.backdrop(),
          Center(child: style.logo(height: look == Look.pocket ? 96 : 130)),
        ],
      ),
    );
  }
}
