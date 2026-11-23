import 'package:flutter/foundation.dart';

import 'models.dart';

/// What the UI needs from the device service. [FakeBackend] implements it
/// on the Mac; [ServiceBackend] talks to the device service.
abstract class PlayerBackend {
  /// Current playback; updates only on changes (play, pause, track, seek).
  ValueListenable<PlayerState> get state;

  /// Gamepad presses read by the device service.
  Stream<PadAction> get buttons;

  Future<List<LibraryItem>> library();

  /// Loads [itemId] at its saved resume position and starts playing.
  /// If it is already loaded, only resumes.
  Future<void> play(String itemId);

  Future<void> togglePause();
  Future<void> nextTrack();

  /// Restarts the current track, or goes to the previous one near its start.
  Future<void> previousTrack();

  void dispose();
}
