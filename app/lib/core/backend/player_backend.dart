import 'package:flutter/foundation.dart';

import '../input/pad_action.dart';
import 'models.dart';

/// What the UI needs from the device service. [FakeBackend] implements it
/// on the Mac; [ServiceBackend] talks to the device service.
abstract class PlayerBackend {
  /// Current playback; updates only on changes (play, pause, track, seek).
  ValueListenable<PlayerState> get state;

  /// Gamepad presses and releases read by the device service.
  Stream<PadEvent> get buttons;

  /// False while the screen sleeps: the UI draws black. Music keeps playing.
  ValueListenable<bool> get screenOn;

  /// Wi-Fi and clock, for the status bar; updates only on changes.
  ValueListenable<DeviceStatus> get status;

  /// Fires when the library changed (e.g. the service's rescan at boot).
  Stream<void> get libraryChanges;

  Future<List<LibraryItem>> library();

  /// Loads [itemId] at its saved resume position and starts playing.
  /// If it is already loaded, only resumes.
  Future<void> play(String itemId);

  Future<void> togglePause();
  Future<void> nextTrack();

  /// Moves within the current track (hold left/right); negative is back.
  Future<void> seekBy(Duration delta);

  /// Restarts the current track, or goes to the previous one near its start.
  Future<void> previousTrack();

  void dispose();
}
