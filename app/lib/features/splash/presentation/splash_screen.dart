import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/look.dart';
import '../../update/domain/update_status.dart';
import '../../update/presentation/update_art.dart';
import '../domain/app_ready_provider.dart';

/// The look whose splash shows: the last one, from `GPI_LOOK` (set from
/// the service's look file by the UI's unit, read before the service
/// answers). The boot splash picks the same.
final splashLookProvider = Provider<Look>(
  (_) => Look.byId(kIsWeb ? null : Platform.environment['GPI_LOOK']),
);

/// Shown while the library loads. Never starts playback.
///
/// After an update's restart this UI can be up before the service is, and
/// that is when a parent wants to know it still goes on: the updater's own
/// status file is read, and while it says the new version is being
/// started and checked, the install's picture and bar show over the
/// splash. No words: the language comes from the service.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  /// How often the updater's file is read again while it installs.
  static const readEvery = Duration(seconds: 2);

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  Timer? _again;
  bool _updating = false;
  double? _progress;

  @override
  void initState() {
    super.initState();
    _read();
    // Only when an update is under way: nothing to read otherwise.
    if (_updating) {
      _again = Timer.periodic(SplashScreen.readEvery, (_) => setState(_read));
    }
  }

  void _read() {
    final status = ref.read(updaterStatusFileProvider)();
    _updating = status?['state'] == 'restarting';
    final progress = status?['progress'];
    _progress = _updating && progress is num ? progress.toDouble() : null;
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(appReadyProvider, (_, next) {
      if (next.hasValue) {
        context.go(Routes.home);
      }
    });
    // The same picture the boot splash showed, so the handover is invisible.
    final splash = Image.asset(
      splashAsset(ref.watch(splashLookProvider)),
      width: 640,
      height: 480,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.none,
      gaplessPlayback: true,
    );
    if (!_updating) return splash;
    const white = Color(0xFFFFFFFF);
    return Stack(
      children: [
        splash,
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: ColoredBox(
            key: const ValueKey('splash-updating'),
            color: const Color(0xD9000000),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(120, 18, 120, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  UpdateArt(
                    progress: _progress,
                    color: white,
                    accent: const Color(0xFFFFC94D),
                  ),
                  if (_progress case final progress?) ...[
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 12,
                        color: white,
                        backgroundColor: const Color(0x4DFFFFFF),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

String splashAsset(Look look) => 'assets/splash/${look.id}.png';
