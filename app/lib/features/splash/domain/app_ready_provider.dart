import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/l10n/language.dart';
import '../../../core/settings/screen_sleep.dart';
import '../../../core/theme/app_theme.dart';
import '../../welcome/domain/setup_done.dart';

/// Shortest time the splash shows, so it doesn't just flash.
final splashMinTimeProvider = Provider<Duration>(
  (_) => const Duration(milliseconds: 1200),
);

/// Completes when the library, the theme, the language and the screen
/// timeout are loaded and the splash has shown long enough.
final appReadyProvider = FutureProvider<void>((ref) async {
  await Future.wait([
    ref.watch(libraryProvider.future),
    // Only the first load: later changes of look don't make it not ready.
    ref.watch(lookProvider.selectAsync((_) => true)),
    ref.watch(languageProvider.selectAsync((_) => true)),
    ref.watch(screenSleepProvider.selectAsync((_) => true)),
    // Decides whether Welcome or the home screen comes next.
    ref.watch(setupDoneProvider.selectAsync((_) => true)),
    Future<void>.delayed(ref.watch(splashMinTimeProvider)),
  ]);
});
