import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';

/// Shortest time the splash shows, so it doesn't just flash.
final splashMinTimeProvider = Provider<Duration>(
  (_) => const Duration(milliseconds: 1200),
);

/// Completes when the library is loaded and the splash has shown long enough.
final appReadyProvider = FutureProvider<void>((ref) async {
  await Future.wait([
    ref.watch(libraryProvider.future),
    Future<void>.delayed(ref.watch(splashMinTimeProvider)),
  ]);
});
