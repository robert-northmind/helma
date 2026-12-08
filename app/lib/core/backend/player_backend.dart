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

  /// Wi-Fi, clock and where the sound goes, for the status bar; updates
  /// only on changes.
  ValueListenable<DeviceStatus> get status;

  /// Fires when the library changed (e.g. the service's rescan at boot).
  Stream<void> get libraryChanges;

  /// The covers and their series, read together.
  Future<Library> library();

  /// [itemId]'s tracks in play order, for an album's song list.
  Future<List<Track>> tracks(String itemId);

  /// Loads [itemId] at its saved resume position and starts playing.
  /// If it is already loaded, only resumes. With [track], starts that
  /// track from its beginning instead (loading the item if needed).
  Future<void> play(String itemId, {int? track});

  Future<void> togglePause();
  Future<void> nextTrack();

  /// Moves within the current track (hold left/right); negative is back.
  Future<void> seekBy(Duration delta);

  /// Restarts the current track, or goes to the previous one near its start.
  Future<void> previousTrack();

  /// Whether Spotify can play, and what it has loaded on the device.
  Future<SpotifyInfo> spotify();

  /// Fires when [spotify] changed: ask it again.
  Stream<void> get spotifyChanges;

  /// A Spotify item that was asked to play didn't start.
  Stream<PlayFailure> get playFailures;

  /// Puts what Spotify plays ([SpotifyInfo.playing]) on the [kind]'s shelf,
  /// in [series] if given (an existing one or a new name); returns the new
  /// item's id. Takes a few seconds; playback then continues as that item.
  /// Something already saved gives its item's id. Throws
  /// [SpotifySaveException] otherwise.
  Future<String> saveSpotify({required ItemKind kind, String? series});

  /// Address and code of the upload site, for the Manage library screen.
  Future<UploadInfo> uploadInfo();

  /// Replaces the upload site's link and code; the old ones stop working.
  Future<void> resetUploadCode();

  /// The Manage library screen opened or closed. The upload site is only open
  /// around it (the service keeps it open a while after it closes).
  Future<void> setUploadOpen(bool open);

  /// The stored look's id (`Look.id`: "pocket", "book", "cassette"), or
  /// null when none is stored. The service keeps it across restarts.
  Future<String?> theme();

  Future<void> setTheme(String name);

  /// What the learning games remember about the child (JSON, see
  /// `LearnProgress`), or null when nothing is stored. The service keeps
  /// it across restarts.
  Future<String?> learnProgress();

  Future<void> setLearnProgress(String json);

  /// Plays the learning games' spoken [clips] (their names) in [language]
  /// (a `Language.code`) one after the other; whatever was still being
  /// said stops. Empty: only stops. Completes when they are said, or cut
  /// short. Playback pauses first.
  Future<void> say(List<String> clips, {required String language});

  /// The stored language's code (`Language.code`: "en", "sv", "de"), or
  /// null when none is stored. The service keeps it across restarts.
  Future<String?> language();

  Future<void> setLanguage(String code);

  /// Seconds without a press before the screen sleeps (0: never), or null
  /// when none is stored. The service keeps it across restarts.
  Future<int?> screenSleep();

  /// Takes effect at once, counting from now.
  Future<void> setScreenSleep(int seconds);

  /// The loudest the device plays through the speaker, headphones and
  /// Bluetooth, which of speaker and headphones is in use, and which max
  /// applies now (the case's wheel turns down from there); null when the
  /// service doesn't say.
  Future<VolumeLimits?> volumeLimits();

  /// Takes effect at once, also on what plays.
  Future<void> setVolumeLimits(VolumeLimits limits);

  /// Whether a parent PIN is set, and how long tries must wait.
  Future<ParentPinState> parentPin();

  /// Tries [pin] (four digits); `ok` when it is the parent PIN.
  Future<ParentPinState> checkParentPin(String pin);

  /// Stores a new parent PIN. Once one is set, [current] must be it.
  Future<ParentPinState> setParentPin(String pin, {String? current});

  /// Whether the first-start setup (language, look, PIN, Wi-Fi, time
  /// zone) is behind this device.
  Future<bool> setupDone();

  /// False as the setup begins (it then shows again until finished), true
  /// at its end.
  Future<void> setSetupDone(bool done);

  /// The clock's time zone and the ones to pick from.
  Future<TimeZoneInfo> timeZone();

  /// The clock shows [id]'s time at once ([DeviceStatus.utcOffset]).
  Future<void> setTimeZone(String id);

  /// Wi-Fi for Parent mode → Wi-Fi: on/off, saved networks, others nearby.
  Future<WifiInfo> wifi();

  /// Fires when Wi-Fi changed (a connect started or ended, a search
  /// finished): ask [wifi] again.
  Stream<void> get wifiChanges;

  /// Wi-Fi on or off; kept across restarts.
  Future<void> setWifiEnabled(bool on);

  /// Looks for networks again; [wifiChanges] fires when done.
  Future<void> scanWifi();

  /// Joins a saved network ([id]) or an open one nearby ([ssid]); false
  /// while Wi-Fi is off. [wifiChanges] fires as it starts and ends.
  Future<bool> connectWifi({String? id, String? ssid});

  /// Forgets a saved network. The last one stays.
  Future<ForgetResult> forgetWifi(String id);

  /// Waits for a phone to send the password of [ssid], a network nearby
  /// that needs one (the upload site's Wi-Fi page; [UploadInfo.wifiUrl]).
  /// [WifiInfo.adding] says how it goes. False when it can't be added
  /// (Wi-Fi off, or the network gone).
  Future<bool> startAddingWifi(String ssid);

  /// No more passwords: the Add network screen closed (also ends the
  /// hotspot).
  Future<void> stopAddingWifi();

  /// Helma's own Wi-Fi on or off while adding a network
  /// ([AddingNetwork.hotspot]; [UploadInfo.wifiUrl] then goes through it).
  /// False when it couldn't.
  Future<bool> setWifiHotspot(bool on);

  /// Bluetooth for Parent mode → Bluetooth: on/off, paired devices, others
  /// found nearby.
  Future<BluetoothInfo> bluetooth();

  /// Fires when Bluetooth changed (a device connected or dropped, a search
  /// found something or ended): ask [bluetooth] again.
  Stream<void> get bluetoothChanges;

  /// Bluetooth on or off; kept across restarts. Off disconnects everything
  /// (the sound goes back to the case).
  Future<void> setBluetoothEnabled(bool on);

  /// Starts a search for devices (about 30 s, [BluetoothInfo.scanning]
  /// meanwhile), or stops one. False while Bluetooth is off.
  Future<bool> setBluetoothScan(bool on);

  /// Pairs [id] if needed and connects it, disconnecting any other; the
  /// sound moves there once connected. False while Bluetooth is off or
  /// when [id] is unknown. [bluetoothChanges] fires as it goes.
  Future<bool> connectBluetooth(String id);

  /// Disconnects [id]; the sound goes back to the case.
  Future<void> disconnectBluetooth(String id);

  /// Forgets (unpairs) [id], disconnecting it first.
  Future<ForgetResult> forgetBluetooth(String id);

  /// Software update for Parent mode → Software update: what runs, what
  /// was found, and how far an install is.
  Future<UpdateInfo> update();

  /// Fires when [update] changed (a check ended, a download moved on, an
  /// install ended): ask it again.
  Stream<void> get updateChanges;

  /// Looks for a newer release; [updateChanges] fires as it goes. False
  /// while an install runs.
  Future<bool> checkForUpdate();

  /// Downloads the release found and installs it. The service and the UI
  /// restart at the end. False when none is available.
  Future<bool> installUpdate();

  /// Stops a download. Nothing once the install itself has started.
  Future<void> cancelUpdate();

  /// [UpdateInfo.notice] was shown.
  Future<void> updateSeen();

  /// The listening timer; updates on changes (started, ran out, locked,
  /// cancelled). Count down from [ListenTimer.endsAt].
  ValueListenable<ListenTimer> get timer;

  /// The length and mode picked last, for Parent mode → Timer.
  Future<TimerChoice> lastTimerChoice();

  /// Starts the listening timer, replacing one that runs; ends a lock.
  Future<void> startTimer({required int minutes, required TimerMode mode});

  /// No timer and no lock.
  Future<void> cancelTimer();

  /// The alarm's "Time's up" was seen ([TimerPhase.done] → off).
  Future<void> dismissTimer();

  /// Storage, memory, temperature and the like, for Device info.
  Future<DeviceInfo> deviceInfo();

  void dispose();
}
