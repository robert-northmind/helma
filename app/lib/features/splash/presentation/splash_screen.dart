import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/look.dart';
import '../domain/app_ready_provider.dart';

/// The look whose splash shows: the last one, from `GPI_LOOK` (set from
/// the service's look file by the UI's unit, read before the service
/// answers). The boot splash picks the same.
final splashLookProvider = Provider<Look>(
  (_) => Look.byId(kIsWeb ? null : Platform.environment['GPI_LOOK']),
);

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
      splashAsset(ref.watch(splashLookProvider)),
      width: 640,
      height: 480,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.none,
      gaplessPlayback: true,
    );
  }
}

String splashAsset(Look look) => 'assets/splash/${look.id}.png';
