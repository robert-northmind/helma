import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/theme/app_theme.dart';

/// Shortest time the splash shows, so it doesn't just flash.
final splashMinTimeProvider = Provider<Duration>(
  (_) => const Duration(milliseconds: 1200),
);

/// Completes when the library and the theme are loaded and the splash has
/// shown long enough.
final appReadyProvider = FutureProvider<void>((ref) async {
  await Future.wait([
    ref.watch(libraryProvider.future),
    // Only the first load: later changes of look don't make it not ready.
    ref.watch(lookProvider.selectAsync((_) => true)),
    Future<void>.delayed(ref.watch(splashMinTimeProvider)),
  ]);
});
