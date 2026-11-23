import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/player_backend.dart';

/// Lives as long as the now playing screen. Kept out of the view model,
/// which rebuilds on every player update and would cancel a running hold.
final skipControllerProvider = Provider.autoDispose<SkipController>((ref) {
  final controller = SkipController(ref.watch(playerBackendProvider));
  ref.onDispose(controller.dispose);
  return controller;
});

/// Tap left/right to skip tracks; hold to seek, faster the longer it's held.
class SkipController {
  SkipController(this._backend);

  static const holdAfter = Duration(milliseconds: 400);
  static const seekEvery = Duration(milliseconds: 250);

  /// Seconds per step: 20x speed at first, 60x after 2 s, 120x after 5 s.
  static int seekStep(int n) => n < 8 ? 5 : (n < 20 ? 15 : 30);

  final PlayerBackend _backend;
  Timer? _hold;
  int? _heldDirection;
  var _seeks = 0;

  /// Left (-1) or right (+1) went down.
  void pressed(int direction) {
    _hold?.cancel();
    _heldDirection = direction;
    _seeks = 0;
    _hold = Timer(holdAfter, () {
      _seek();
      _hold = Timer.periodic(seekEvery, (_) => _seek());
    });
  }

  void released(int direction) {
    if (direction != _heldDirection) return;
    _hold?.cancel();
    _heldDirection = null;
    if (_seeks > 0) return; // was a hold
    direction < 0 ? _backend.previousTrack() : _backend.nextTrack();
  }

  void _seek() {
    final step = seekStep(_seeks++) * _heldDirection!;
    _backend.seekBy(Duration(seconds: step));
  }

  void dispose() => _hold?.cancel();
}
