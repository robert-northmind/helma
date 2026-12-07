import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';

/// Software update as the service last said; null until it answered. Read
/// at start and again whenever the service says it changed, for as long as
/// the app runs: an install ends with the UI restarting, and the new UI
/// has to find it still under way, or how it ended.
final updateStatusProvider =
    NotifierProvider<UpdateStatusNotifier, UpdateInfo?>(
      UpdateStatusNotifier.new,
    );

class UpdateStatusNotifier extends Notifier<UpdateInfo?> {
  /// How long until the next try when the service didn't answer.
  static const retryAfter = Duration(seconds: 2);
  Timer? _retry;

  @override
  UpdateInfo? build() {
    final backend = ref.watch(playerBackendProvider);
    final changes = backend.updateChanges.listen((_) => refresh());
    ref.onDispose(() {
      changes.cancel();
      _retry?.cancel();
    });
    Future.microtask(refresh);
    return null;
  }

  /// Asks the service again.
  Future<void> refresh() async {
    _retry?.cancel();
    try {
      final info = await ref.read(playerBackendProvider).update();
      if (ref.mounted) state = info;
    } on Object catch (e) {
      // Restarting, perhaps for an update.
      debugPrint('update status: $e');
      if (ref.mounted) _retry = Timer(retryAfter, refresh);
    }
  }

  /// How the last install ended was shown.
  Future<void> seen() async {
    try {
      await ref.read(playerBackendProvider).updateSeen();
    } on Object catch (e) {
      debugPrint('update seen: $e');
    }
    await refresh();
  }
}

/// Reads the updater's own status file (`system/update/gpi-update`); null
/// when there is none or it can't be read. For the splash only: after an
/// update's restart the UI may be up while the service isn't, which is
/// exactly when it matters. Everywhere else the service is asked.
final updaterStatusFileProvider = Provider<Map<String, Object?>? Function()>(
  (_) => readUpdaterStatus,
);

Map<String, Object?>? readUpdaterStatus() {
  if (kIsWeb || !Platform.isLinux) return null;
  try {
    final status = jsonDecode(
      File('/opt/gpi/update/status.json').readAsStringSync(),
    );
    return status is Map<String, Object?> ? status : null;
  } on Object {
    return null;
  }
}
