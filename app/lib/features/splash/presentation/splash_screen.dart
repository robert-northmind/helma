import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../domain/app_ready_provider.dart';

/// Shown while the library loads. Never starts playback.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(appReadyProvider, (_, next) {
      if (next.hasValue) {
        context.go(Routes.home);
      }
    });
    // The same picture the boot splash showed, so the handover is invisible.
    return Image.asset(
      'assets/splash.png',
      width: 640,
      height: 480,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.none,
      gaplessPlayback: true,
    );
  }
}
