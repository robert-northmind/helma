import 'package:equatable/equatable.dart';

/// The two shelves: music (songs, albums, mixes) and stories (audiobooks,
/// radio plays).
enum ItemKind { album, audiobook }

/// Where an item plays from: files on the device, or streamed by Spotify.
enum ItemSource { local, spotify }

/// One cover in the library: an album or a story.
class LibraryItem extends Equatable {
  const LibraryItem({
    required this.id,
    required this.title,
    required this.kind,
    required this.trackCount,
    this.source = ItemSource.local,
    this.series,
    this.lastPlayed,
    this.coverUrl,
    this.color = 0xff4a6fa5,
    this.resumeTrack = 0,
    this.resumeTrackTitle = '',
    this.resumePosition = Duration.zero,
  });

  final String id;
  final String title;
  final ItemKind kind;
  final int trackCount;

  /// A Spotify item behaves like a local one; its cover carries Spotify's
  /// mark.
  final ItemSource source;

  /// The series it is an episode of ("Cleo"), or for music its artist or
  /// collection; null when it stands alone.
  final String? series;

  /// When it last played; null if never. Saved by the service.
  final DateTime? lastPlayed;

  /// Pre-sized cover image served by the device service. Null shows a
  /// generated placeholder in [color].
  final String? coverUrl;
  final int color;

  /// Where playback would continue; saved by the service.
  final int resumeTrack;
  final String resumeTrackTitle;
  final Duration resumePosition;

  bool get startsFromBeginning =>
      resumeTrack == 0 && resumePosition < const Duration(seconds: 1);

  LibraryItem withResume(
    int track,
    String trackTitle,
    Duration position, {
    DateTime? lastPlayed,
  }) => LibraryItem(
    id: id,
    title: title,
    kind: kind,
    trackCount: trackCount,
    source: source,
    series: series,
    lastPlayed: lastPlayed ?? this.lastPlayed,
    coverUrl: coverUrl,
    color: color,
    resumeTrack: track,
    resumeTrackTitle: trackTitle,
    resumePosition: position,
  );

  @override
  List<Object?> get props => [
    id,
    title,
    kind,
    trackCount,
    source,
    series,
    lastPlayed,
    coverUrl,
    color,
    resumeTrack,
    resumeTrackTitle,
    resumePosition,
  ];
}

/// One track of an item: a song of an album, a chapter of a story.
class Track extends Equatable {
  const Track({required this.title, required this.duration});

  final String title;
  final Duration duration;

  @override
  List<Object?> get props => [title, duration];
}

/// A group of items of one kind that share [LibraryItem.series]. It exists
/// while an item names it.
class Series extends Equatable {
  const Series({
    required this.name,
    required this.kind,
    this.coverUrl,
    this.color = 0xff4a6fa5,
  });

  final String name;
  final ItemKind kind;

  /// The series' own cover, else its first episode's. Null shows a
  /// placeholder in [color].
  final String? coverUrl;
  final int color;

  @override
  List<Object?> get props => [name, kind, coverUrl, color];
}

/// Everything on the device: the covers and what the service knows about
/// their series.
class Library extends Equatable {
  const Library({this.items = const [], this.series = const []});

  final List<LibraryItem> items;
  final List<Series> series;

  @override
  List<Object?> get props => [items, series];
}

/// Where the sound comes out. The case switches between its speaker and the
/// headphone jack by itself and tells nobody, so a parent says which of
/// those two. [bluetooth]: a Bluetooth device plays; the device knows that
/// itself.
enum VolumeOutput { speaker, headphones, bluetooth }

/// The loudest the device plays through each [VolumeOutput], in percent,
/// which of speaker and headphones a parent says is in use ([active]), and
/// which max applies right now ([inUse]: [active], or Bluetooth while a
/// Bluetooth device plays) (`GET /api/max-volume`).
class VolumeLimits extends Equatable {
  const VolumeLimits({
    this.active = VolumeOutput.speaker,
    this.speaker = 70,
    this.headphones = 50,
    this.bluetooth = 50,
    VolumeOutput? inUse,
  }) : inUse = inUse ?? active;

  /// Speaker or headphones, never Bluetooth.
  final VolumeOutput active;
  final int speaker, headphones, bluetooth;
  final VolumeOutput inUse;

  int percent(VolumeOutput output) => switch (output) {
    VolumeOutput.speaker => speaker,
    VolumeOutput.headphones => headphones,
    VolumeOutput.bluetooth => bluetooth,
  };

  /// [inUse] follows a new [active] unless a Bluetooth device plays.
  VolumeLimits copyWith({
    VolumeOutput? active,
    int? speaker,
    int? headphones,
    int? bluetooth,
    VolumeOutput? inUse,
  }) => VolumeLimits(
    active: active ?? this.active,
    speaker: speaker ?? this.speaker,
    headphones: headphones ?? this.headphones,
    bluetooth: bluetooth ?? this.bluetooth,
    inUse:
        inUse ??
        (this.inUse == VolumeOutput.bluetooth
            ? VolumeOutput.bluetooth
            : active ?? this.active),
  );

  @override
  List<Object?> get props => [active, speaker, headphones, bluetooth, inUse];
}

/// Why a Spotify item didn't start.
enum PlayFailReason {
  /// The device has no Wi-Fi; Spotify wasn't asked.
  offline,

  /// Spotify can't play now (no session, or it didn't load the item).
  unavailable,
}

/// A Spotify item that was asked to play and didn't start.
typedef PlayFailure = ({String itemId, PlayFailReason reason});

/// Spotify on the device (`GET /api/spotify`).
class SpotifyInfo extends Equatable {
  const SpotifyInfo({
    this.enabled = false,
    this.available = false,
    this.playing,
  });

  /// The service runs with Spotify.
  final bool enabled;

  /// Spotify can play now (its client runs and is logged in).
  final bool available;

  /// What Spotify has loaded on the device, if anything.
  final SpotifyPlaying? playing;

  @override
  List<Object?> get props => [enabled, available, playing];
}

/// What Spotify has loaded on the device: a saved item, or something a
/// phone started there (cast) that isn't on a shelf.
class SpotifyPlaying extends Equatable {
  const SpotifyPlaying({
    required this.uri,
    required this.title,
    this.saveable = false,
    this.kind = ItemKind.album,
    this.trackTitle = '',
    this.artist = '',
    this.coverUrl,
    this.playing = false,
    this.itemId,
  });

  final String uri;

  /// The album's, playlist's or audiobook's name.
  final String title;

  /// It can go on a shelf (an album, playlist or audiobook).
  final bool saveable;

  /// The shelf the service suggests for it.
  final ItemKind kind;
  final String trackTitle;

  /// The track's artist; empty if unknown.
  final String artist;

  /// Its cover on Spotify's servers.
  final String? coverUrl;
  final bool playing;

  /// The saved item it already is; null: not on a shelf.
  final String? itemId;

  @override
  List<Object?> get props => [
    uri,
    title,
    saveable,
    kind,
    trackTitle,
    artist,
    coverUrl,
    playing,
    itemId,
  ];
}

/// Why saving what Spotify plays didn't work.
enum SpotifySaveError { nothingPlaying, unavailable, failed }

class SpotifySaveException implements Exception {
  const SpotifySaveException(this.error);
  final SpotifySaveError error;

  @override
  String toString() => 'SpotifySaveException(${error.name})';
}

/// Snapshot of playback, sent by the backend only when something changes.
///
/// The position is not streamed: the UI extrapolates it from [position] and
/// [receivedAt] while [playing].
class PlayerState extends Equatable {
  const PlayerState({
    this.itemId,
    this.trackIndex = 0,
    this.trackCount = 0,
    this.trackTitle = '',
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.playing = false,
    this.starting = false,
    required this.receivedAt,
  });

  PlayerState.idle() : this(receivedAt: DateTime.now());

  /// Loaded item, or null when nothing has been chosen since boot.
  final String? itemId;
  final int trackIndex;
  final int trackCount;
  final String trackTitle;
  final Duration position;
  final Duration duration;
  final bool playing;

  /// Asked to play and not heard yet: Spotify is loading the item. Never
  /// together with [playing].
  final bool starting;
  final DateTime receivedAt;

  @override
  List<Object?> get props => [
    itemId,
    trackIndex,
    trackCount,
    trackTitle,
    position,
    duration,
    playing,
    starting,
    receivedAt,
  ];

  Duration positionAt(DateTime now) {
    if (!playing) return position;
    final p = position + now.difference(receivedAt);
    return p > duration ? duration : p;
  }
}

/// Where a parent adds music from a phone or computer: the upload site the
/// device service runs on the home network.
class UploadInfo extends Equatable {
  const UploadInfo({
    this.url,
    required this.address,
    required this.code,
    this.wifiUrl,
    this.wifiAddress = '',
  });

  /// Opens the site signed in, for the QR code. Null without Wi-Fi.
  final String? url;

  /// The site's address to type on a computer, e.g. `gpi-music.local:8080`.
  final String address;

  /// 4 digits the site asks for when opened without [url].
  final String code;

  /// The page where a phone types a Wi-Fi password, signed in (the QR code
  /// of Add network). Null without Wi-Fi.
  final String? wifiUrl;

  /// The same page to type, e.g. `gpi-music.local:8080/wifi`.
  final String wifiAddress;

  @override
  List<Object?> get props => [url, address, code, wifiUrl, wifiAddress];
}

enum WifiState { connected, searching, disconnected, off }

/// What the status bar shows, from the device service.
class DeviceStatus extends Equatable {
  const DeviceStatus({
    required this.wifi,
    this.bars = 0,
    required this.clockSet,
    this.audio = AudioRoute.speaker,
    this.utcOffset,
  });

  /// Before the service has reported anything.
  const DeviceStatus.unknown() : this(wifi: WifiState.off, clockSet: false);

  final WifiState wifi;

  /// Signal strength 1–4 while connected, else 0.
  final int bars;

  /// The clock is right: synced this boot (the Pi has no clock battery).
  final bool clockSet;

  /// Where the sound goes now.
  final AudioRoute audio;

  /// Minutes the clock shown is ahead of UTC, in the time zone picked;
  /// null while none is: the system's local time shows.
  final int? utcOffset;

  DeviceStatus copyWith({
    WifiState? wifi,
    int? bars,
    bool? clockSet,
    AudioRoute? audio,
    int? utcOffset,
  }) => DeviceStatus(
    wifi: wifi ?? this.wifi,
    bars: bars ?? this.bars,
    clockSet: clockSet ?? this.clockSet,
    audio: audio ?? this.audio,
    utcOffset: utcOffset ?? this.utcOffset,
  );

  @override
  List<Object?> get props => [wifi, bars, clockSet, audio, utcOffset];
}

/// A time zone of the picker (`GET /api/timezone`): its IANA [id], the
/// [city] it is named after, and the minutes it is ahead of UTC now.
class TimeZoneChoice extends Equatable {
  const TimeZoneChoice({
    required this.id,
    required this.city,
    required this.offset,
  });

  final String id;
  final String city;
  final int offset;

  /// "UTC+1", "UTC−3:30", "UTC".
  String get label {
    if (offset == 0) return 'UTC';
    final h = offset.abs() ~/ 60;
    final m = offset.abs() % 60;
    return 'UTC${offset < 0 ? '−' : '+'}$h'
        '${m == 0 ? '' : ':${m.toString().padLeft(2, '0')}'}';
  }

  @override
  List<Object?> get props => [id, city, offset];
}

/// The clock's time zone: the one picked ([zone]; null: none yet, the
/// system's applies), the service's [guess] to offer first, and the
/// [zones] to pick from, west to east.
class TimeZoneInfo extends Equatable {
  const TimeZoneInfo({this.zone, required this.guess, required this.zones});

  final String? zone;
  final String guess;
  final List<TimeZoneChoice> zones;

  @override
  List<Object?> get props => [zone, guess, zones];
}

/// Where the sound goes: the case (its speaker or the headphone jack), or
/// a Bluetooth device.
enum AudioRoute { speaker, bluetooth }

/// Whether the Pi's supply voltage is enough (it has no battery gauge, so
/// this is the closest hint of a flat battery or a weak charger).
enum PowerState {
  ok,

  /// Under-voltage now.
  low,

  /// Under-voltage earlier since boot, fine now.
  wasLow,
}

/// What Settings → Device info shows; read from the service while that
/// screen is open. A null field couldn't be read (e.g. on the Mac).
class DeviceInfo extends Equatable {
  const DeviceInfo({
    this.storageFree,
    this.storageTotal,
    this.memoryFree,
    this.memoryTotal,
    this.temperature,
    this.power,
    this.wifiConnected,
    this.wifi,
    this.address,
    this.uptime,
    this.version,
  });

  /// Bytes on the data partition, where the library is.
  final int? storageFree, storageTotal;

  /// Bytes of RAM; free is what programs could still use.
  final int? memoryFree, memoryTotal;

  /// The chip's temperature, °C.
  final double? temperature;
  final PowerState? power;

  /// Whether Wi-Fi is connected; null when unknown (the service couldn't
  /// tell).
  final bool? wifiConnected;

  /// The Wi-Fi network's name while connected.
  final String? wifi;

  /// The IPv4 address on Wi-Fi.
  final String? address;

  /// Time since boot.
  final Duration? uptime;

  /// The release's version, e.g. `0.1.0+42` (see scripts/deploy.sh).
  final String? version;

  @override
  List<Object?> get props => [
    storageFree,
    storageTotal,
    memoryFree,
    memoryTotal,
    temperature,
    power,
    wifiConnected,
    wifi,
    address,
    uptime,
    version,
  ];
}

/// The parent PIN's state, or the answer to a try (see
/// `service/gpi_service/parent_pin.py`).
class ParentPinState extends Equatable {
  const ParentPinState({this.isSet = true, this.ok = false, this.wait = 0});

  /// A PIN has been chosen. Before that, Parent mode asks for a new one.
  final bool isSet;

  /// The PIN tried was right (or the new one was stored).
  final bool ok;

  /// Seconds until the next try is allowed, after too many wrong ones.
  final int wait;

  @override
  List<Object?> get props => [isSet, ok, wait];
}

/// Wi-Fi as Parent mode → Wi-Fi shows it (`GET /api/wifi`).
/// hotspot: Helma's own Wi-Fi is on (Add network, without a shared
/// network for the phone).
enum WifiLink { connected, connecting, disconnected, hotspot, off, unavailable }

/// Why the last try to join a saved network failed.
enum WifiError { wrongPassword, notFound, timeout, failed }

class SavedNetwork extends Equatable {
  const SavedNetwork({
    required this.id,
    required this.name,
    this.current = false,
    this.connecting = false,
    this.inRange = false,
    this.bars = 0,
    this.secure = true,
    this.neverConnected = false,
    this.error,
  });

  /// NetworkManager's profile id.
  final String id;
  final String name;

  /// Helma is on it now.
  final bool current;
  final bool connecting;
  final bool inRange;

  /// Signal 1–4 when in range.
  final int bars;
  final bool secure;
  final bool neverConnected;
  final WifiError? error;

  @override
  List<Object?> get props => [
    id,
    name,
    current,
    connecting,
    inRange,
    bars,
    secure,
    neverConnected,
    error,
  ];
}

/// A network in range that isn't saved.
class NearbyNetwork extends Equatable {
  const NearbyNetwork({
    required this.ssid,
    this.bars = 0,
    this.secure = true,
    this.enterprise = false,
  });

  final String ssid;
  final int bars;
  final bool secure;

  /// A company network (802.1X) or an old WEP one: Helma can't join it.
  final bool enterprise;

  @override
  List<Object?> get props => [ssid, bars, secure, enterprise];
}

/// How adding a network from a phone goes.
enum AddingState { waiting, connecting, connected, failed }

/// A network nearby being added: Helma waits for a phone to send its
/// password.
class AddingNetwork extends Equatable {
  const AddingNetwork({
    required this.ssid,
    this.state = AddingState.waiting,
    this.error,
    this.hotspot,
  });

  final String ssid;
  final AddingState state;

  /// Why the last password didn't work ([AddingState.failed]).
  final WifiError? error;

  /// Helma's own Wi-Fi, while it's on for the phone.
  final Hotspot? hotspot;

  @override
  List<Object?> get props => [ssid, state, error, hotspot];
}

/// Helma's own Wi-Fi for adding a network without any other: a phone
/// joins it, then opens the upload site through it.
class Hotspot extends Equatable {
  const Hotspot({
    required this.ssid,
    required this.password,
    this.joined = false,
  });

  final String ssid;
  final String password;

  /// A phone was heard on it.
  final bool joined;

  /// For a phone's camera: joins [ssid] with [password].
  String get joinCode => 'WIFI:T:WPA;S:${_qr(ssid)};P:${_qr(password)};;';

  static String _qr(String s) =>
      s.replaceAllMapped(RegExp(r'[\\;,:"]'), (m) => '\\${m[0]}');

  @override
  List<Object?> get props => [ssid, password, joined];
}

class WifiInfo extends Equatable {
  const WifiInfo({
    this.enabled = true,
    this.link = WifiLink.unavailable,
    this.network,
    this.connectingTo,
    this.saved = const [],
    this.nearby = const [],
    this.adding,
  });

  final bool enabled;
  final WifiLink link;

  /// The connected network's name.
  final String? network;

  /// The saved network being joined.
  final String? connectingTo;
  final List<SavedNetwork> saved;
  final List<NearbyNetwork> nearby;

  /// The network being added from a phone, if any.
  final AddingNetwork? adding;

  @override
  List<Object?> get props => [
    enabled,
    link,
    network,
    connectingTo,
    saved,
    nearby,
    adding,
  ];
}

/// Bluetooth as Parent mode → Bluetooth shows it (`GET /api/bluetooth`).
class BluetoothInfo extends Equatable {
  const BluetoothInfo({
    this.enabled = false,
    this.available = false,
    this.scanning = false,
    this.audio = AudioRoute.speaker,
    this.devices = const [],
    this.nearby = const [],
  });

  /// The setting: Bluetooth on or off.
  final bool enabled;

  /// False: no adapter, or BlueZ doesn't answer.
  final bool available;

  /// A search for devices runs (about 30 s).
  final bool scanning;
  final AudioRoute audio;

  /// Paired devices, connected first, then the most recently used.
  final List<BluetoothDevice> devices;

  /// Audio devices found by the last search that aren't paired, strongest
  /// first.
  final List<BluetoothDevice> nearby;

  /// The connected device, if any.
  BluetoothDevice? get connected =>
      devices.where((d) => d.connected).firstOrNull;

  @override
  List<Object?> get props => [
    enabled,
    available,
    scanning,
    audio,
    devices,
    nearby,
  ];
}

enum BluetoothKind { headphones, speaker }

/// What a device is busy with.
enum BluetoothBusy { pairing, connecting, disconnecting }

/// Why the last try with a device failed.
enum BluetoothError {
  /// Off, or out of range.
  notFound,

  /// Pairing was refused or timed out: it wasn't in pairing mode.
  pairingMode,

  /// Its pairing no longer matches (e.g. paired with a phone since).
  pairedElsewhere,

  /// It doesn't play sound.
  notAudio,
  failed,
}

class BluetoothDevice extends Equatable {
  const BluetoothDevice({
    required this.id,
    this.name,
    this.kind = BluetoothKind.headphones,
    this.connected = false,
    this.busy,
    this.error,
  });

  /// Opaque, from the service.
  final String id;

  /// Null when the device didn't say.
  final String? name;
  final BluetoothKind kind;
  final bool connected;
  final BluetoothBusy? busy;
  final BluetoothError? error;

  BluetoothDevice copyWith({
    String? name,
    BluetoothKind? kind,
    bool? connected,
    BluetoothBusy? Function()? busy,
    BluetoothError? Function()? error,
  }) => BluetoothDevice(
    id: id,
    name: name ?? this.name,
    kind: kind ?? this.kind,
    connected: connected ?? this.connected,
    busy: busy != null ? busy() : this.busy,
    error: error != null ? error() : this.error,
  );

  @override
  List<Object?> get props => [id, name, kind, connected, busy, error];
}

/// How forgetting a network went.
enum ForgetResult { done, failed }

/// What happens when the listening timer runs out.
enum TimerMode {
  /// The sound stops and a jingle plays; "Time's up" until a button.
  alarm,

  /// The same, then Helma stays locked until the parent PIN.
  lock,
}

enum TimerPhase {
  off,
  running,

  /// The alarm went off: "Time's up" shows until a button is pressed.
  done,

  /// Nothing plays until the parent PIN is entered on the lock screen.
  locked,
}

/// The listening timer (Parent mode → Timer), kept by the device service.
class ListenTimer extends Equatable {
  const ListenTimer({
    this.phase = TimerPhase.off,
    this.mode = TimerMode.alarm,
    this.endsAt,
  });

  final TimerPhase phase;

  /// The running one's, or the last one's.
  final TimerMode mode;

  /// When it runs out, while [phase] is running.
  final DateTime? endsAt;

  /// The time's-up or lock screen covers everything.
  bool get blocks => phase == TimerPhase.done || phase == TimerPhase.locked;

  /// Time left at [now], while running.
  Duration? leftAt(DateTime now) {
    final end = endsAt;
    if (phase != TimerPhase.running || end == null) return null;
    final left = end.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  @override
  List<Object?> get props => [phase, mode, endsAt];
}

/// What Parent mode → Timer starts from: the length and mode picked last.
typedef TimerChoice = ({int minutes, TimerMode mode});

/// Where Parent mode → Software update is (`GET /api/update`'s state).
enum UpdatePhase {
  /// Nothing looked for yet.
  idle,
  checking,
  upToDate,

  /// A newer release was found: [UpdateInfo.available].
  available,

  /// A newer release was found, but the device has to be set up from a
  /// computer again before it can be installed.
  needsSetup,
  downloading,

  /// From here the updater has the release; nothing stops it, and it ends
  /// with a restart of the service and the UI.
  verifying,
  installing,
  restarting,

  /// [UpdateInfo.error] says why.
  failed;

  /// The updater runs: no way out of the screen until it has ended.
  bool get locked =>
      this == verifying || this == installing || this == restarting;
}

/// Why a check or an install failed.
enum UpdateError {
  /// No internet.
  offline,

  /// GitHub answered no: no such repository, or it needs a token.
  unreachable,

  /// The release isn't signed by a key this device accepts.
  signature,

  /// The battery is too low to install safely.
  power,

  /// Not enough free space.
  disk,

  /// The download wasn't the file the release names.
  checksum,

  /// The device has to be set up from a computer again first.
  needsSetup,

  /// The device was switched off while it installed.
  interrupted,

  /// The new release didn't come up; the one before runs again.
  unhealthy,
  failed,
}

/// How the last install ended.
enum UpdateResult { done, rolledBack, failed }

/// What the updater is doing while [UpdatePhase.locked].
enum UpdateStep {
  /// Copying the download and checking its signature and checksum.
  copy,
  unpack,

  /// Sharing unchanged files with the release before.
  link,
  restart,

  /// The new release runs and has to prove healthy.
  check,

  /// It didn't: the release before comes back.
  rollback,
}

/// A newer release, as found by a check.
class AvailableUpdate extends Equatable {
  const AvailableUpdate({required this.version, this.size, this.notes = ''});

  /// As deploy.sh's: `0.2.0+123`.
  final String version;

  /// The download, in bytes; null when not known.
  final int? size;

  /// The release's text, shortened.
  final String notes;

  @override
  List<Object?> get props => [version, size, notes];
}

/// How the last install ended, until the UI has shown it.
class UpdateNotice extends Equatable {
  const UpdateNotice({required this.result, this.version, this.error});

  final UpdateResult result;

  /// The release that was (or wasn't) installed.
  final String? version;
  final UpdateError? error;

  @override
  List<Object?> get props => [result, version, error];
}

/// Software update as Parent mode → Software update shows it
/// (`GET /api/update`).
class UpdateInfo extends Equatable {
  const UpdateInfo({
    this.phase = UpdatePhase.idle,
    this.version,
    this.available,
    this.progress,
    this.step,
    this.error,
    this.notice,
  });

  final UpdatePhase phase;

  /// The running release (`0.2.0+123`); null when the service doesn't say.
  final String? version;

  /// The release found; also while it downloads and installs.
  final AvailableUpdate? available;

  /// 0..1: of the download while downloading; of the whole install while
  /// [UpdatePhase.locked] (null when the updater doesn't say).
  final double? progress;

  /// While [UpdatePhase.locked]; null when the updater doesn't say.
  final UpdateStep? step;

  /// An install runs, or how the last one ended hasn't been seen: its
  /// screen covers every other one.
  bool get covers => phase.locked || notice != null;

  /// With [UpdatePhase.failed].
  final UpdateError? error;
  final UpdateNotice? notice;

  @override
  List<Object?> get props => [
    phase,
    version,
    available,
    progress,
    step,
    error,
    notice,
  ];
}

/// deploy.sh's `0.1.0+42` as `0.1.0 (42)`, `0.1.0+42-dirty` as
/// `0.1.0 (42, dirty)`; anything else as it is.
String versionLabel(String release) {
  final m = RegExp(r'^([^+\s]+)\+(\d+)(-dirty)?$').firstMatch(release);
  if (m == null) return release;
  return '${m[1]} (${m[2]}${m[3] == null ? '' : ', dirty'})';
}
