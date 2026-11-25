import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'backend_providers.dart';
import 'models.dart';

/// The upload site's links and code; asked again when Wi-Fi comes or goes
/// (the links need the GPi's address). For Manage library and Add network.
final uploadInfoProvider = FutureProvider.autoDispose<UploadInfo>((ref) {
  ref.watch(deviceStatusProvider.select((s) => s.wifi));
  return ref.watch(playerBackendProvider).uploadInfo();
});

/// Watched by a screen that hands out the upload site: the site is open
/// while one is shown (and a while after).
final uploadSiteOpenProvider = Provider.autoDispose<void>((ref) {
  final backend = ref.watch(playerBackendProvider);
  Future<void> tell(bool open) async {
    try {
      await backend.setUploadOpen(open);
    } on Object catch (e) {
      debugPrint('upload site open=$open: $e');
    }
  }

  tell(true);
  ref.onDispose(() => tell(false));
});
