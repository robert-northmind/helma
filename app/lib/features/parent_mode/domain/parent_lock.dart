import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';

/// Whether Parent mode is open: the PIN that opened it, null while locked.
/// Kept so Change PIN can prove the current one. Locks again when the
/// screen sleeps and when the screen leaves Parent mode (see the router).
final parentLockProvider = NotifierProvider<ParentLock, String?>(
  ParentLock.new,
);

class ParentLock extends Notifier<String?> {
  @override
  String? build() {
    ref.listen(screenOnProvider, (_, on) {
      if (!on) lock();
    });
    return null;
  }

  bool get unlocked => state != null;

  void unlock(String pin) => state = pin;

  void lock() {
    if (state != null) state = null;
  }
}
