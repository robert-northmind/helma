import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';

class ManageLibraryUiState extends Equatable {
  const ManageLibraryUiState({this.info, this.failed = false});

  /// Null until the service has answered, and when it [failed] to.
  final UploadInfo? info;
  final bool failed;

  @override
  List<Object?> get props => [info, failed];
}

abstract interface class ManageLibraryActions {
  /// Y: a new link and code, so the ones handed out before stop working.
  Future<void> newCode();
}

/// Asked again when Wi-Fi comes or goes: the link needs the GPi's address.
final _uploadInfoProvider = FutureProvider.autoDispose<UploadInfo>((ref) {
  ref.watch(deviceStatusProvider.select((s) => s.wifi));
  return ref.watch(playerBackendProvider).uploadInfo();
});

/// The upload site is open while this screen is (and a while after).
final _siteOpenProvider = Provider.autoDispose<void>((ref) {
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

final manageLibraryViewModelProvider =
    NotifierProvider.autoDispose<ManageLibraryViewModel, ManageLibraryUiState>(
      ManageLibraryViewModel.new,
    );

class ManageLibraryViewModel extends Notifier<ManageLibraryUiState>
    implements ManageLibraryActions {
  @override
  ManageLibraryUiState build() {
    ref.watch(_siteOpenProvider);
    final info = ref.watch(_uploadInfoProvider);
    // While asking again, the last answer stays on screen.
    return info.hasError
        ? const ManageLibraryUiState(failed: true)
        : ManageLibraryUiState(info: info.value);
  }

  @override
  Future<void> newCode() async {
    try {
      await ref.read(playerBackendProvider).resetUploadCode();
    } on Object catch (e) {
      debugPrint('new code: $e');
    }
    if (ref.mounted) ref.invalidate(_uploadInfoProvider);
  }
}
