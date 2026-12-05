import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';
import '../../../core/backend/player_backend.dart';

/// Software update as the service reports it; asked again when it says
/// something changed.
final updateInfoProvider = FutureProvider.autoDispose<UpdateInfo>((ref) {
  final backend = ref.watch(playerBackendProvider);
  final changes = backend.updateChanges.listen((_) => ref.invalidateSelf());
  ref.onDispose(changes.cancel);
  return backend.update();
});

class UpdateUiState extends Equatable {
  const UpdateUiState({this.info, this.confirm = false});

  /// Null until the service answered.
  final UpdateInfo? info;

  /// Asking whether to install the release found (A yes, B no).
  final bool confirm;

  UpdatePhase get phase => info?.phase ?? UpdatePhase.idle;

  @override
  List<Object?> get props => [info, confirm];
}

abstract interface class UpdateActions {
  /// A: OK on how the last install ended; ask before installing the
  /// release found, and install it once asked; otherwise look again.
  /// Nothing while a check, a download or an install runs.
  Future<void> activate();

  /// B: don't install after all, or stop the download. True if it was
  /// used here, or while the install runs (when nothing leaves the
  /// screen); false: go back.
  bool back();
}

final updateViewModelProvider =
    NotifierProvider.autoDispose<UpdateViewModel, UpdateUiState>(
      UpdateViewModel.new,
    );

/// Parent mode → Software update. Looks for a newer release when it opens.
/// Leaving the screen stops a download; once the install itself runs,
/// nothing leaves it. How the last install ended shows first and counts
/// as seen when the screen is left.
class UpdateViewModel extends Notifier<UpdateUiState> implements UpdateActions {
  // For leaving the screen, when the state can't be read any more.
  UpdatePhase _phase = UpdatePhase.idle;
  bool _notice = false;

  @override
  UpdateUiState build() {
    ref.listen(updateInfoProvider, (_, next) {
      if (next.value case final info?) _show(info);
    });
    final backend = ref.read(playerBackendProvider);
    Future.microtask(_open);
    ref.onDispose(() => unawaited(_leave(backend, _phase, _notice)));
    return const UpdateUiState();
  }

  static Future<void> _leave(
    PlayerBackend backend,
    UpdatePhase phase,
    bool notice,
  ) async {
    try {
      if (phase == UpdatePhase.downloading) await backend.cancelUpdate();
      if (notice) await backend.updateSeen();
    } on Object catch (e) {
      debugPrint('update leave: $e');
    }
  }

  void _show(UpdateInfo info) {
    _phase = info.phase;
    _notice = info.notice != null;
    state = UpdateUiState(
      info: info,
      // Asking about a release that is no longer on offer: nothing to ask.
      confirm: state.confirm && info.phase == UpdatePhase.available,
    );
  }

  Future<void> _open() async {
    try {
      final info = await ref.read(updateInfoProvider.future);
      if (!ref.mounted) return;
      _show(info);
      if (info.notice == null) await _check();
    } on Object catch (e) {
      debugPrint('update: $e');
    }
  }

  Future<void> _check() async {
    if (!ref.mounted) return;
    final phase = state.phase;
    if (phase.locked ||
        phase == UpdatePhase.downloading ||
        phase == UpdatePhase.checking) {
      return;
    }
    await _run('check', () => ref.read(playerBackendProvider).checkForUpdate());
  }

  @override
  Future<void> activate() async {
    final info = state.info;
    if (info == null) return;
    if (state.confirm) {
      state = UpdateUiState(info: info);
      await _run(
        'install',
        () => ref.read(playerBackendProvider).installUpdate(),
      );
    } else if (info.notice != null) {
      await _run('seen', () => ref.read(playerBackendProvider).updateSeen());
      await _check();
    } else if (info.phase == UpdatePhase.available) {
      state = UpdateUiState(info: info, confirm: true);
    } else {
      await _check();
    }
  }

  @override
  bool back() {
    if (state.confirm) {
      state = UpdateUiState(info: state.info);
      return true;
    }
    if (state.phase.locked) return true;
    if (state.phase == UpdatePhase.downloading) {
      unawaited(
        _run('cancel', () => ref.read(playerBackendProvider).cancelUpdate()),
      );
      return true;
    }
    return false;
  }

  /// Runs [what] and reads the state again.
  Future<void> _run(String name, Future<void> Function() what) async {
    try {
      await what();
    } on Object catch (e) {
      debugPrint('update $name: $e');
    }
    if (ref.mounted) ref.invalidate(updateInfoProvider);
  }
}
