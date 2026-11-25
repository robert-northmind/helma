import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';
import '../../../core/backend/upload_site.dart';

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

final manageLibraryViewModelProvider =
    NotifierProvider.autoDispose<ManageLibraryViewModel, ManageLibraryUiState>(
      ManageLibraryViewModel.new,
    );

class ManageLibraryViewModel extends Notifier<ManageLibraryUiState>
    implements ManageLibraryActions {
  @override
  ManageLibraryUiState build() {
    ref.watch(uploadSiteOpenProvider);
    final info = ref.watch(uploadInfoProvider);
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
    if (ref.mounted) ref.invalidate(uploadInfoProvider);
  }
}
