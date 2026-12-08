import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';

/// Whether the first-start setup is behind this device; while it isn't,
/// the router keeps every screen on Welcome. Loaded while the splash shows
/// (the splash waits for it).
final setupDoneProvider = AsyncNotifierProvider<SetupDone, bool>(SetupDone.new);

class SetupDone extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    try {
      return await ref.watch(playerBackendProvider).setupDone();
    } on Object catch (e) {
      // No answer: don't hold a device that is in use on Welcome.
      debugPrint('setup done: $e');
      return true;
    }
  }

  /// The setup began: it shows again until [finish], also after a restart.
  Future<void> begin() => _store(false);

  /// The last step was done: on to the home screen.
  Future<void> finish() async {
    state = const AsyncData(true);
    await _store(true);
  }

  Future<void> _store(bool done) async {
    try {
      await ref.read(playerBackendProvider).setSetupDone(done);
    } on Object catch (e) {
      debugPrint('setup done=$done: not saved: $e');
    }
  }
}
