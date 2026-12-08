import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'player_backend.dart';
import '../input/pad_action.dart';
import 'models.dart';

class _FakeItem {
  _FakeItem(this.item, this.tracks);
  final LibraryItem item;
  final List<(String, Duration)> tracks;
}

class _Resume {
  int track = 0;
  Duration position = Duration.zero;
  DateTime? lastPlayed;
}

/// In-memory backend for the Mac. Keeps resume positions and the time of
/// the last play per item, starts
/// paused with nothing loaded (never autoplays), and only uses a timer for
/// the end of the current track. With [settingsFile], the look, the
/// language and the screen timeout are kept there across launches, as the
/// service keeps them on the device.
class FakeBackend implements PlayerBackend {
  FakeBackend({
    this.latency = const Duration(milliseconds: 30),
    this.settingsFile,
    this.spotifyStart = Duration.zero,
  }) {
    _readSettings();
  }

  final Duration latency;

  /// How long a Spotify item takes to start ([PlayerState.starting]
  /// meanwhile); zero: it plays at once.
  final Duration spotifyStart;

  /// JSON `{"theme": id, "language": code, "screenSleep": seconds,
  /// "maxVolume": {active, speaker, headphones, bluetooth}}`; null:
  /// in memory only.
  final File? settingsFile;

  void _readSettings() {
    try {
      if (settingsFile?.existsSync() != true) return;
      final j = jsonDecode(settingsFile!.readAsStringSync());
      if (j is! Map<String, Object?>) return;
      themeName = j['theme'] as String?;
      languageCode = j['language'] as String?;
      screenSleepSeconds = j['screenSleep'] as int?;
      if (j['maxVolume'] case {
        'active': final String active,
        'speaker': final int speaker,
        'headphones': final int headphones,
      }) {
        final bluetooth = (j['maxVolume']! as Map)['bluetooth'];
        volume = VolumeLimits(
          active: active == 'headphones'
              ? VolumeOutput.headphones
              : VolumeOutput.speaker,
          speaker: speaker,
          headphones: headphones,
          bluetooth: bluetooth is int ? bluetooth : 50,
        );
      }
      learnJson = j['learn'] as String?;
    } on Object catch (e) {
      debugPrint('fake settings: $e');
    }
  }

  Future<void> _writeSettings() async {
    final file = settingsFile;
    if (file == null) return;
    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'theme': themeName,
          'language': languageCode,
          'screenSleep': screenSleepSeconds,
          if (volume case final v?)
            'maxVolume': {
              'active': v.active.name,
              'speaker': v.speaker,
              'headphones': v.headphones,
              'bluetooth': v.bluetooth,
            },
          if (learnJson != null) 'learn': learnJson,
        }),
      );
    } on Object catch (e) {
      debugPrint('fake settings: not saved: $e');
    }
  }

  /// Stories: two series and two on their own. Music: one artist with two
  /// albums and five on their own. One Penny Pig story and one album are
  /// Spotify's. Two were played before, so the shelves show their order.
  static final List<_FakeItem> _items = [
    _book(
      'conni-1',
      'Folge 1: Cleo auf dem Bauernhof',
      0xffd1495b,
      5,
      420,
      'Cleo',
    ),
    _book(
      'conni-2',
      'Folge 2: Cleo lernt reiten',
      0xffe07a5f,
      5,
      430,
      'Cleo',
      DateTime(2026, 3, 14, 18, 30),
    ),
    _book('conni-3', 'Folge 3: Cleo geht zelten', 0xfff2cc8f, 6, 410, 'Cleo'),
    _book('conni-10', 'Folge 10: Cleo backt Pizza', 0xff81b29a, 4, 440, 'Cleo'),
    _book('peppa-1', 'Muddy Puddles', 0xffe56b9f, 3, 300, 'Penny Pig'),
    _book('peppa-2', 'The Tree House', 0xff7fb069, 3, 310, 'Penny Pig'),
    _book('peppa-3', "Daddy Pig's Birthday", 0xff4a6fa5, 3, 320, 'Penny Pig'),
    _book(
      'peppa-4',
      'Windy Castle',
      0xfff2cc8f,
      4,
      330,
      'Penny Pig',
      null,
      ItemSource.spotify,
    ),
    _book('fox', 'The Brave Little Fox', 0xff3d7a5c, 12, 540),
    _book('moon', 'A Trip to the Moon', 0xff3d405b, 6, 900),
    _album('songs', 'Morning Songs', 0xffe07a5f, 8, 150),
    _album('animals', 'Animal Sounds', 0xfff2cc8f, 10, 95),
    _album(
      'lullabies',
      'Lullabies',
      0xff81b29a,
      9,
      180,
      null,
      DateTime(2026, 3, 13, 19, 45),
    ),
    _album('dance', 'Dance Party', 0xffd1495b, 11, 165),
    _album(
      'summer',
      'Summer Hits',
      0xff3d7a5c,
      12,
      175,
      null,
      null,
      ItemSource.spotify,
    ),
    _album('beans-1', 'Jump Around', 0xff4a6fa5, 9, 140, 'The Jelly Beans'),
    _album('beans-2', 'Sleepy Time', 0xff3d405b, 7, 170, 'The Jelly Beans'),
  ];

  static const _seriesColors = {
    'Cleo': 0xffd1495b,
    'Penny Pig': 0xffe56b9f,
    'The Jelly Beans': 0xff4a6fa5,
  };

  static _FakeItem _album(
    String id,
    String t,
    int c,
    int n,
    int secs, [
    String? series,
    DateTime? lastPlayed,
    ItemSource source = ItemSource.local,
  ]) => _FakeItem(
    LibraryItem(
      id: id,
      title: t,
      kind: ItemKind.album,
      trackCount: n,
      source: source,
      series: series,
      lastPlayed: lastPlayed,
      color: c,
    ),
    [for (var i = 1; i <= n; i++) ('Song $i', Duration(seconds: secs + i * 7))],
  );

  static _FakeItem _book(
    String id,
    String t,
    int c,
    int n,
    int secs, [
    String? series,
    DateTime? lastPlayed,
    ItemSource source = ItemSource.local,
  ]) => _FakeItem(
    LibraryItem(
      id: id,
      title: t,
      kind: ItemKind.audiobook,
      trackCount: n,
      source: source,
      series: series,
      lastPlayed: lastPlayed,
      color: c,
    ),
    [
      for (var i = 1; i <= n; i++)
        ('Chapter $i', Duration(seconds: secs + i * 13)),
    ],
  );

  final _state = ValueNotifier(PlayerState.idle());
  final _resume = <String, _Resume>{};
  Timer? _trackEnd;

  @override
  ValueListenable<PlayerState> get state => _state;

  @override
  Stream<PadEvent> get buttons => const Stream.empty();

  final _libraryChanges = StreamController<void>.broadcast();

  @override
  Stream<void> get libraryChanges => _libraryChanges.stream;

  /// Saved from Spotify while the app runs, after the fixed [_items].
  final _saved = <_FakeItem>[];

  List<_FakeItem> get _all => [..._items, ..._saved];

  final _spotifyChanges = StreamController<void>.broadcast();

  @override
  Stream<void> get spotifyChanges => _spotifyChanges.stream;

  final _playFailures = StreamController<PlayFailure>.broadcast();

  @override
  Stream<PlayFailure> get playFailures => _playFailures.stream;

  /// Like the service: a Spotify item doesn't start without Wi-Fi or
  /// without Spotify; what plays keeps playing.
  bool _spotifyRefuses(String itemId) {
    final item = _all.where((i) => i.item.id == itemId).firstOrNull?.item;
    if (item?.source != ItemSource.spotify) return false;
    final reason = status.value.wifi != WifiState.connected
        ? PlayFailReason.offline
        : !spotifyAvailable
        ? PlayFailReason.unavailable
        : null;
    if (reason == null) return false;
    if (!_disposed) _playFailures.add((itemId: itemId, reason: reason));
    return true;
  }

  void _spotifyChanged() {
    if (!_disposed && !_spotifyChanges.isClosed) _spotifyChanges.add(null);
  }

  /// What a phone started on the device and isn't on a shelf: the player
  /// then has no item ([PlayerState.itemId] null) but plays.
  ({SpotifyPlaying album, _FakeItem item})? _cast;

  /// Whether Spotify can play (tests).
  var spotifyAvailable = true;

  /// How long a fake save takes; the service's takes a few seconds.
  Duration spotifySaveTime = const Duration(seconds: 2);

  /// Tests: [saveSpotify] fails with this.
  SpotifySaveError? spotifySaveError;

  /// What [castFromPhone] plays unless told otherwise: an album of a band
  /// that has no series yet.
  static const castAlbum = SpotifyPlaying(
    uri: 'spotify:album:forest-friends',
    title: 'Forest Friends',
    saveable: true,
    artist: 'The Acorns',
  );

  /// A phone picks Helma as its speaker in Spotify and starts [album],
  /// which isn't saved: it plays with no item loaded. With
  /// `--dart-define=GPI_FAKE_CAST=true` the Mac app starts like this.
  void castFromPhone([SpotifyPlaying album = castAlbum]) {
    _saveResume();
    _cast = (
      album: album,
      item: _album(
        '',
        album.title,
        0xff3d7a5c,
        6,
        160,
        null,
        null,
        ItemSource.spotify,
      ),
    );
    _load(null, 0, Duration.zero, playing: true);
    _spotifyChanged();
  }

  /// The phone stops playing on the device.
  void castEnds() {
    if (_cast == null) return;
    _cast = null;
    _trackEnd?.cancel();
    _state.value = PlayerState.idle();
    _spotifyChanged();
  }

  @override
  Future<SpotifyInfo> spotify() async {
    await Future<void>.delayed(latency);
    final s = _state.value;
    final loaded = _all.where((i) => i.item.id == s.itemId).firstOrNull?.item;
    return SpotifyInfo(
      enabled: true,
      available: spotifyAvailable,
      playing: !spotifyAvailable
          ? null
          : switch (_cast) {
              final cast? => SpotifyPlaying(
                uri: cast.album.uri,
                title: cast.album.title,
                saveable: cast.album.saveable,
                kind: cast.album.kind,
                trackTitle: s.trackTitle,
                artist: cast.album.artist,
                coverUrl: cast.album.coverUrl,
                playing: s.playing,
              ),
              null when loaded?.source == ItemSource.spotify => SpotifyPlaying(
                uri: 'spotify:album:${loaded!.id}',
                title: loaded.title,
                saveable: true,
                kind: loaded.kind,
                trackTitle: s.trackTitle,
                playing: s.playing,
                itemId: loaded.id,
              ),
              null => null,
            },
    );
  }

  @override
  Future<String> saveSpotify({required ItemKind kind, String? series}) async {
    await Future<void>.delayed(spotifySaveTime);
    if (spotifySaveError case final error?) throw SpotifySaveException(error);
    if (!spotifyAvailable) {
      throw const SpotifySaveException(SpotifySaveError.unavailable);
    }
    final cast = _cast;
    final s = _state.value;
    if (cast == null) {
      // Already saved: its item.
      final loaded = _all.where((i) => i.item.id == s.itemId).firstOrNull;
      if (loaded?.item.source == ItemSource.spotify) return loaded!.item.id;
      throw const SpotifySaveException(SpotifySaveError.nothingPlaying);
    }
    final id = 'spotify-${_saved.length + 1}';
    _saved.add(
      _FakeItem(
        LibraryItem(
          id: id,
          title: cast.album.title,
          kind: kind,
          trackCount: cast.item.tracks.length,
          source: ItemSource.spotify,
          series: series,
          color: cast.item.item.color,
        ),
        cast.item.tracks,
      ),
    );
    // Plays on where it was, as the new item.
    _cast = null;
    _load(id, s.trackIndex, s.positionAt(DateTime.now()), playing: s.playing);
    if (!_libraryChanges.isClosed) _libraryChanges.add(null);
    _spotifyChanged();
    return id;
  }

  /// The Mac has no service to put the screen to sleep; tests set it.
  @override
  final ValueNotifier<bool> screenOn = ValueNotifier(true);

  /// Connected with good signal, clock set; tests change it.
  @override
  final ValueNotifier<DeviceStatus> status = ValueNotifier(
    const DeviceStatus(wifi: WifiState.connected, bars: 3, clockSet: true),
  );

  var _uploadCodes = 0;

  /// A made-up address; no link while [status] has no Wi-Fi.
  @override
  Future<UploadInfo> uploadInfo() async {
    await Future<void>.delayed(latency);
    final code = '${(4821 + _uploadCodes * 1357) % 10000}'.padLeft(4, '0');
    return UploadInfo(
      url: status.value.wifi == WifiState.connected
          ? 'http://192.168.1.50:8080/?t=fake-token-$code'
          : null,
      address: 'gpi-music.local:8080',
      code: code,
      wifiUrl: _adding?.hotspot != null
          ? 'http://10.42.0.1:8080/wifi?t=fake-token-$code'
          : status.value.wifi == WifiState.connected
          ? 'http://192.168.1.50:8080/wifi?t=fake-token-$code'
          : null,
      wifiAddress: _adding?.hotspot != null
          ? '10.42.0.1:8080/wifi'
          : 'gpi-music.local:8080/wifi',
    );
  }

  @override
  Future<void> resetUploadCode() async {
    await Future<void>.delayed(latency);
    _uploadCodes++;
  }

  /// Whether the Manage library screen said it's shown (for tests).
  var uploadOpen = false;

  @override
  Future<void> setUploadOpen(bool open) async => uploadOpen = open;

  /// What the learning games stored; null: nothing yet.
  String? learnJson;

  @override
  Future<String?> learnProgress() async => learnJson;

  @override
  Future<void> setLearnProgress(String json) async {
    learnJson = json;
    await _writeSettings();
  }

  /// The clips asked for, newest last. Nothing sounds: on the Mac the
  /// learning games play their clips themselves.
  final said = <List<String>>[];

  /// The language of the newest of [said].
  String? saidIn;

  @override
  Future<void> say(List<String> clips, {required String language}) async {
    if (clips.isEmpty) return;
    said.add(clips);
    saidIn = language;
  }

  /// The stored look's id; null: none stored yet.
  String? themeName;

  @override
  Future<String?> theme() async {
    await Future<void>.delayed(latency);
    return themeName;
  }

  @override
  Future<void> setTheme(String name) async {
    await Future<void>.delayed(latency);
    themeName = name;
    await _writeSettings();
  }

  /// The stored language's code; null: none stored yet.
  String? languageCode;

  @override
  Future<String?> language() async {
    await Future<void>.delayed(latency);
    return languageCode;
  }

  @override
  Future<void> setLanguage(String code) async {
    await Future<void>.delayed(latency);
    languageCode = code;
    await _writeSettings();
  }

  /// The stored screen timeout in seconds; null: none stored yet. The Mac
  /// never sleeps the screen; only stored.
  int? screenSleepSeconds;

  @override
  Future<int?> screenSleep() async {
    await Future<void>.delayed(latency);
    return screenSleepSeconds;
  }

  @override
  Future<void> setScreenSleep(int seconds) async {
    await Future<void>.delayed(latency);
    screenSleepSeconds = seconds;
    await _writeSettings();
  }

  /// The stored max volumes; null: none stored yet. Only stored: the fake
  /// plays no sound.
  VolumeLimits? volume;

  @override
  Future<VolumeLimits?> volumeLimits() async {
    await Future<void>.delayed(latency);
    final v = volume;
    if (bluetoothInfo.audio == AudioRoute.speaker) {
      return v?.copyWith(inUse: v.active);
    }
    return (v ?? const VolumeLimits()).copyWith(inUse: VolumeOutput.bluetooth);
  }

  @override
  Future<void> setVolumeLimits(VolumeLimits limits) async {
    await Future<void>.delayed(latency);
    volume = limits;
    await _writeSettings();
  }

  final _wifiChanges = StreamController<void>.broadcast();

  @override
  Stream<void> get wifiChanges => _wifiChanges.stream;

  /// Three saved networks: Home (connected; joins again in 2 s), Grandma
  /// (fails: wrong password), Cabin (out of range); nearby an open café,
  /// a neighbour's and a company network. Tests change it.
  WifiInfo wifiInfo = const WifiInfo(
    link: WifiLink.connected,
    network: 'Home',
    saved: [
      SavedNetwork(
        id: 'home',
        name: 'Home',
        current: true,
        inRange: true,
        bars: 3,
      ),
      SavedNetwork(id: 'grandma', name: 'Grandma', inRange: true, bars: 2),
      SavedNetwork(id: 'cabin', name: 'Cabin'),
    ],
    nearby: [
      NearbyNetwork(ssid: 'Café Lumen', bars: 3, secure: false),
      NearbyNetwork(ssid: 'Neighbour 5G', bars: 2),
      NearbyNetwork(ssid: 'Office', bars: 1, enterprise: true),
    ],
  );

  /// How long a fake connect takes.
  Duration wifiConnectTime = const Duration(seconds: 2);

  var _disposed = false;

  /// The network being added; kept over every [_setWifi].
  AddingNetwork? _adding;

  void _setWifi(WifiInfo info) {
    if (_disposed) return;
    wifiInfo = WifiInfo(
      enabled: info.enabled,
      link: info.link,
      network: info.network,
      connectingTo: info.connectingTo,
      saved: info.saved,
      nearby: info.nearby,
      adding: _adding,
    );
    status.value = status.value.copyWith(
      wifi: switch (info.link) {
        WifiLink.connected => WifiState.connected,
        WifiLink.connecting => WifiState.searching,
        WifiLink.disconnected => WifiState.disconnected,
        WifiLink.off || WifiLink.unavailable => WifiState.off,
        WifiLink.hotspot => WifiState.disconnected,
      },
      bars: info.saved.where((n) => n.current).firstOrNull?.bars ?? 0,
    );
    if (!_wifiChanges.isClosed) _wifiChanges.add(null);
  }

  @override
  Future<WifiInfo> wifi() async {
    await Future<void>.delayed(latency);
    return wifiInfo;
  }

  @override
  Future<void> setWifiEnabled(bool on) async {
    await Future<void>.delayed(latency);
    final w = wifiInfo;
    _setWifi(
      WifiInfo(
        enabled: on,
        link: on ? WifiLink.disconnected : WifiLink.off,
        saved: [
          for (final n in w.saved)
            SavedNetwork(
              id: n.id,
              name: n.name,
              inRange: n.inRange,
              bars: n.bars,
              secure: n.secure,
              error: n.error,
            ),
        ],
        nearby: w.nearby,
      ),
    );
    // Back on: joins Home by itself, as NetworkManager does.
    if (on) unawaited(connectWifi(id: 'home'));
  }

  @override
  Future<void> scanWifi() async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!_wifiChanges.isClosed) _wifiChanges.add(null);
  }

  @override
  Future<bool> connectWifi({String? id, String? ssid}) async {
    await Future<void>.delayed(latency);
    if (!wifiInfo.enabled) return false;
    final w = wifiInfo;
    var saved = w.saved;
    if (ssid != null) {
      final near = w.nearby.firstWhere((n) => n.ssid == ssid);
      saved = [
        ...saved,
        SavedNetwork(
          id: ssid,
          name: ssid,
          inRange: true,
          bars: near.bars,
          secure: false,
        ),
      ];
      id = ssid;
    }
    final target = saved.firstWhere((n) => n.id == id);
    SavedNetwork with_(
      SavedNetwork n, {
      bool current = false,
      bool connecting = false,
      WifiError? error,
    }) => SavedNetwork(
      id: n.id,
      name: n.name,
      current: current,
      connecting: connecting,
      inRange: n.inRange,
      bars: n.bars,
      secure: n.secure,
      error: error,
    );
    _setWifi(
      WifiInfo(
        link: WifiLink.connecting,
        connectingTo: target.name,
        saved: [
          for (final n in saved)
            n.id == id ? with_(n, connecting: true) : with_(n, error: n.error),
        ],
        nearby: [
          for (final n in w.nearby)
            if (n.ssid != ssid) n,
        ],
      ),
    );
    await Future<void>.delayed(wifiConnectTime);
    final error = !target.inRange
        ? WifiError.notFound
        : target.id == 'grandma'
        ? WifiError.wrongPassword
        : null;
    // A failed try leaves Helma offline (NetworkManager would go back to
    // another saved network after a while).
    _setWifi(
      WifiInfo(
        link: error == null ? WifiLink.connected : WifiLink.disconnected,
        network: error == null ? target.name : null,
        saved: [
          for (final n in wifiInfo.saved)
            n.id == id
                ? with_(n, current: error == null, error: error)
                : with_(n, error: n.error),
        ],
        nearby: wifiInfo.nearby,
      ),
    );
    return true;
  }

  @override
  Future<ForgetResult> forgetWifi(String id) async {
    await Future<void>.delayed(latency);
    final w = wifiInfo;
    final gone = w.saved.firstWhere((n) => n.id == id);
    _setWifi(
      WifiInfo(
        enabled: w.enabled,
        link: gone.current ? WifiLink.disconnected : w.link,
        network: gone.current ? null : w.network,
        saved: [
          for (final n in w.saved)
            if (n.id != id) n,
        ],
        nearby: [
          ...w.nearby,
          if (gone.inRange)
            NearbyNetwork(
              ssid: gone.name,
              bars: gone.bars,
              secure: gone.secure,
            ),
        ],
      ),
    );
    return ForgetResult.done;
  }

  @override
  Future<bool> startAddingWifi(String ssid) async {
    await Future<void>.delayed(latency);
    final ok =
        wifiInfo.enabled &&
        wifiInfo.nearby.any((n) => n.ssid == ssid && n.secure && !n.enterprise);
    if (ok) {
      _adding = AddingNetwork(ssid: ssid);
      _setWifi(wifiInfo);
    }
    return ok;
  }

  @override
  Future<void> stopAddingWifi() async {
    final hadHotspot = _adding?.hotspot != null;
    _adding = null;
    _setWifi(wifiInfo);
    if (hadHotspot) await setWifiHotspot(false);
  }

  /// Whether [setWifiHotspot] works (tests).
  var hotspotWorks = true;

  /// The link while the hotspot is on.
  WifiLink _beforeHotspot = WifiLink.connected;
  String? _networkBeforeHotspot;

  @override
  Future<bool> setWifiHotspot(bool on) async {
    await Future<void>.delayed(latency);
    final adding = _adding;
    if (on && (adding == null || !hotspotWorks)) return false;
    final w = wifiInfo;
    if (on && adding?.hotspot == null) {
      _beforeHotspot = w.link;
      _networkBeforeHotspot = w.network;
      _adding = _withHotspot(
        adding!,
        const Hotspot(ssid: 'Helma-1A2B', password: '48151623'),
      );
      _setWifi(
        WifiInfo(
          link: WifiLink.hotspot,
          saved: _notCurrent(w.saved),
          nearby: w.nearby,
        ),
      );
    } else if (!on && w.link == WifiLink.hotspot) {
      if (adding != null) _adding = _withHotspot(adding, null);
      // NetworkManager joins the saved network again.
      _setWifi(
        WifiInfo(
          link: _beforeHotspot,
          network: _networkBeforeHotspot,
          saved: [
            for (final n in w.saved)
              _copy(n, current: n.name == _networkBeforeHotspot),
          ],
          nearby: w.nearby,
        ),
      );
    }
    return true;
  }

  /// Tests: a phone joined the hotspot.
  void phoneJoinsHotspot() {
    final adding = _adding;
    final h = adding?.hotspot;
    if (adding == null || h == null) return;
    _adding = _withHotspot(
      adding,
      Hotspot(ssid: h.ssid, password: h.password, joined: true),
    );
    _setWifi(wifiInfo);
  }

  static AddingNetwork _withHotspot(AddingNetwork a, Hotspot? h) =>
      AddingNetwork(ssid: a.ssid, state: a.state, error: a.error, hotspot: h);

  static SavedNetwork _copy(SavedNetwork n, {bool current = false}) =>
      SavedNetwork(
        id: n.id,
        name: n.name,
        current: current,
        inRange: n.inRange,
        bars: n.bars,
        secure: n.secure,
        error: n.error,
      );

  static List<SavedNetwork> _notCurrent(List<SavedNetwork> saved) => [
    for (final n in saved) _copy(n),
  ];

  /// Tests: a phone sends [password] for the network being added. One
  /// starting with "wrong" fails; others join after [wifiConnectTime].
  Future<void> phoneSendsPassword(String password) async {
    final adding = _adding;
    if (adding == null) return;
    final viaHotspot = adding.hotspot != null;
    if (viaHotspot) await setWifiHotspot(false);
    _adding = AddingNetwork(ssid: adding.ssid, state: AddingState.connecting);
    final w = wifiInfo;
    _setWifi(
      WifiInfo(
        link: WifiLink.connecting,
        connectingTo: adding.ssid,
        saved: w.saved,
        nearby: w.nearby,
      ),
    );
    await Future<void>.delayed(wifiConnectTime);
    if (password.startsWith('wrong')) {
      _adding = AddingNetwork(
        ssid: adding.ssid,
        state: AddingState.failed,
        error: WifiError.wrongPassword,
      );
      _setWifi(
        WifiInfo(
          link: w.network != null ? WifiLink.connected : WifiLink.disconnected,
          network: w.network,
          saved: w.saved,
          nearby: w.nearby,
        ),
      );
      if (viaHotspot) await setWifiHotspot(true);
      return;
    }
    if (_adding != null) {
      _adding = AddingNetwork(ssid: adding.ssid, state: AddingState.connected);
    }
    final near = w.nearby.firstWhere((n) => n.ssid == adding.ssid);
    _setWifi(
      WifiInfo(
        link: WifiLink.connected,
        network: adding.ssid,
        saved: [
          SavedNetwork(
            id: adding.ssid,
            name: adding.ssid,
            current: true,
            inRange: true,
            bars: near.bars,
          ),
          for (final n in w.saved)
            SavedNetwork(
              id: n.id,
              name: n.name,
              inRange: n.inRange,
              bars: n.bars,
              secure: n.secure,
              error: n.error,
            ),
        ],
        nearby: [
          for (final n in w.nearby)
            if (n.ssid != adding.ssid) n,
        ],
      ),
    );
  }

  /// The parent PIN as typed (the service keeps only a hash); null: none
  /// chosen yet. Tests set it.
  String? parentPinValue;
  var _pinFails = 0;
  DateTime _pinWaitUntil = DateTime(0);

  int get _pinWait {
    final left = _pinWaitUntil.difference(DateTime.now());
    return left.isNegative ? 0 : (left.inMilliseconds / 1000).ceil();
  }

  /// As the service: three free tries, then 30 s, doubling.
  ParentPinState _pinTried(bool ok) {
    if (ok) {
      _pinFails = 0;
    } else if (++_pinFails >= 3) {
      _pinWaitUntil = DateTime.now().add(
        Duration(seconds: 30 << (_pinFails - 3).clamp(0, 5)),
      );
    }
    return ParentPinState(ok: ok, wait: _pinWait);
  }

  /// Ends a wait after wrong PINs at once (for tests).
  void parentPinWaitOver() => _pinWaitUntil = DateTime(0);

  @override
  Future<ParentPinState> parentPin() async {
    await Future<void>.delayed(latency);
    return ParentPinState(isSet: parentPinValue != null, wait: _pinWait);
  }

  @override
  Future<ParentPinState> checkParentPin(String pin) async {
    await Future<void>.delayed(latency);
    if (_pinWait > 0) return ParentPinState(wait: _pinWait);
    return _pinTried(pin == parentPinValue);
  }

  @override
  Future<ParentPinState> setParentPin(String pin, {String? current}) async {
    await Future<void>.delayed(latency);
    if (parentPinValue != null) {
      if (_pinWait > 0) return ParentPinState(wait: _pinWait);
      final answer = _pinTried(current == parentPinValue);
      if (!answer.ok) return answer;
    }
    parentPinValue = pin;
    return const ParentPinState(ok: true);
  }

  /// False: a fresh device, the first-start setup shows.
  bool setupIsDone = true;

  @override
  Future<bool> setupDone() async {
    await Future<void>.delayed(latency);
    return setupIsDone;
  }

  @override
  Future<void> setSetupDone(bool done) async {
    await Future<void>.delayed(latency);
    setupIsDone = done;
  }

  /// The zone picked; null: none yet.
  String? timeZoneId;
  String timeZoneGuess = 'Europe/Berlin';
  List<TimeZoneChoice> timeZones = const [
    TimeZoneChoice(id: 'America/New_York', city: 'New York', offset: -300),
    TimeZoneChoice(id: 'Europe/London', city: 'London', offset: 0),
    TimeZoneChoice(id: 'Europe/Berlin', city: 'Berlin', offset: 60),
    TimeZoneChoice(id: 'Europe/Stockholm', city: 'Stockholm', offset: 60),
    TimeZoneChoice(id: 'Europe/Helsinki', city: 'Helsinki', offset: 120),
    TimeZoneChoice(id: 'Asia/Kolkata', city: 'Kolkata', offset: 330),
    TimeZoneChoice(id: 'Asia/Tokyo', city: 'Tokyo', offset: 540),
  ];

  @override
  Future<TimeZoneInfo> timeZone() async {
    await Future<void>.delayed(latency);
    return TimeZoneInfo(
      zone: timeZoneId,
      guess: timeZoneGuess,
      zones: timeZones,
    );
  }

  @override
  Future<void> setTimeZone(String id) async {
    await Future<void>.delayed(latency);
    timeZoneId = id;
    final zone = timeZones.firstWhere((z) => z.id == id);
    status.value = status.value.copyWith(utcOffset: zone.offset);
  }

  /// Made-up numbers like a Pi Zero 2 W's with a 64 GB card; tests change
  /// it.
  DeviceInfo device = const DeviceInfo(
    storageFree: 50097090560,
    storageTotal: 53547008000,
    memoryFree: 155607040,
    memoryTotal: 435179520,
    temperature: 43.5,
    power: PowerState.ok,
    wifiConnected: true,
    wifi: 'Home',
    address: '192.168.1.50',
    uptime: Duration(hours: 3, minutes: 9),
    version: '0.1.0+42',
  );

  @override
  Future<DeviceInfo> deviceInfo() async {
    await Future<void>.delayed(latency);
    return device;
  }

  @override
  Future<Library> library() async {
    await Future<void>.delayed(latency);
    _saveResume();
    final items = [
      for (final i in _all)
        if (_resume[i.item.id] case final r?)
          i.item.withResume(
            r.track,
            i.tracks[r.track].$1,
            r.position,
            lastPlayed: r.lastPlayed,
          )
        else
          i.item.withResume(0, i.tracks.first.$1, Duration.zero),
    ];
    // Like the service: one entry per series named by an item. They have
    // no cover of their own here, so each shows a placeholder.
    final series = <(ItemKind, String), Series>{
      for (final i in items)
        if (i.series case final name?)
          (i.kind, name): Series(
            name: name,
            kind: i.kind,
            color: _seriesColors[name] ?? i.color,
          ),
    };
    return Library(items: items, series: series.values.toList());
  }

  @override
  Future<List<Track>> tracks(String itemId) async {
    await Future<void>.delayed(latency);
    final item = _all.firstWhere((i) => i.item.id == itemId);
    return [
      for (final (n, (title, duration)) in item.tracks.indexed)
        Track(title: trackTitle(itemId, n, title), duration: duration),
    ];
  }

  @override
  Future<void> play(String itemId, {int? track}) async {
    await Future<void>.delayed(latency);
    if (_locked) return;
    final s = _state.value;
    if (!(s.itemId == itemId && track == null) && _spotifyRefuses(itemId)) {
      return;
    }
    if (track != null) {
      if (s.itemId != itemId) _saveResume();
      _start(itemId, track, Duration.zero);
      return;
    }
    if (s.itemId == itemId) {
      if (!s.playing && !s.starting) _emit(playing: true);
      return;
    }
    _saveResume();
    final r = _resume[itemId] ?? _Resume();
    _start(itemId, r.track, r.position);
  }

  /// Plays [itemId]; a Spotify item first loads for [spotifyStart].
  void _start(String itemId, int track, Duration pos) {
    final spotify =
        _all.firstWhere((i) => i.item.id == itemId).item.source ==
        ItemSource.spotify;
    if (!spotify || spotifyStart == Duration.zero) {
      _load(itemId, track, pos, playing: true);
      return;
    }
    _load(itemId, track, pos, playing: false, starting: true);
    final loading = _state.value;
    Timer(spotifyStart, () {
      if (!_disposed && identical(_state.value, loading)) {
        _emit(playing: true);
      }
    });
  }

  @override
  Future<void> togglePause() async {
    await Future<void>.delayed(latency);
    if (_locked || !_loaded || _state.value.starting) return;
    _emit(playing: !_state.value.playing);
  }

  @override
  Future<void> nextTrack() async {
    await Future<void>.delayed(latency);
    if (!_locked) _skip(1);
  }

  @override
  Future<void> seekBy(Duration delta) async {
    await Future<void>.delayed(latency);
    final s = _state.value;
    if (!_loaded) return;
    var pos = s.positionAt(DateTime.now()) + delta;
    if (pos < Duration.zero) pos = Duration.zero;
    final last = s.duration - const Duration(seconds: 1);
    if (pos > last) pos = last;
    _load(s.itemId, s.trackIndex, pos, playing: s.playing);
  }

  @override
  Future<void> previousTrack() async {
    await Future<void>.delayed(latency);
    final s = _state.value;
    if (!_loaded) return;
    if (s.positionAt(DateTime.now()) > const Duration(seconds: 3) ||
        s.trackIndex == 0) {
      _load(s.itemId, s.trackIndex, Duration.zero, playing: s.playing);
    } else {
      _skip(-1);
    }
  }

  /// An item is loaded, or a phone's cast plays.
  bool get _loaded => _state.value.itemId != null || _cast != null;

  void _skip(int delta) {
    final s = _state.value;
    if (!_loaded) return;
    // A cast reports no track count.
    final count = s.itemId == null ? _cast!.item.tracks.length : s.trackCount;
    final next = s.trackIndex + delta;
    if (next >= count) {
      // End of the item: rewind to the first track and stop.
      _load(s.itemId, 0, Duration.zero, playing: false);
      return;
    }
    _load(
      s.itemId,
      next.clamp(0, count - 1),
      Duration.zero,
      playing: s.playing,
    );
  }

  /// The title of [itemId]'s [track] as played; tests can make it longer.
  @protected
  String trackTitle(String itemId, int track, String title) => title;

  /// [itemId] null: the phone's cast.
  void _load(
    String? itemId,
    int track,
    Duration pos, {
    required bool playing,
    bool starting = false,
  }) {
    final hadCast = _cast != null;
    if (itemId != null) _cast = null; // an item takes over from the phone
    final item = itemId == null
        ? _cast!.item
        : _all.firstWhere((i) => i.item.id == itemId);
    final (fakeTitle, duration) = item.tracks[track];
    final title = itemId == null
        ? fakeTitle
        : trackTitle(itemId, track, fakeTitle);
    _state.value = PlayerState(
      itemId: itemId,
      trackIndex: track,
      trackCount: itemId == null ? 0 : item.tracks.length,
      trackTitle: title,
      position: pos,
      duration: duration,
      playing: playing,
      starting: starting,
      receivedAt: DateTime.now(),
    );
    _saveResume();
    _scheduleTrackEnd();
    // Spotify's answer names the track, and a cast may have ended.
    if (hadCast || item.item.source == ItemSource.spotify) _spotifyChanged();
  }

  void _emit({required bool playing}) {
    final s = _state.value;
    final now = DateTime.now();
    _state.value = PlayerState(
      itemId: s.itemId,
      trackIndex: s.trackIndex,
      trackCount: s.trackCount,
      trackTitle: s.trackTitle,
      position: s.positionAt(now),
      duration: s.duration,
      playing: playing,
      receivedAt: now,
    );
    _saveResume();
    _scheduleTrackEnd();
  }

  void _saveResume() {
    final s = _state.value;
    if (s.itemId == null) return;
    final now = DateTime.now();
    _resume.putIfAbsent(s.itemId!, _Resume.new)
      ..track = s.trackIndex
      ..position = s.positionAt(now)
      ..lastPlayed = now;
  }

  void _scheduleTrackEnd() {
    _trackEnd?.cancel();
    final s = _state.value;
    if (!s.playing) return;
    _trackEnd = Timer(s.duration - s.position, () => _skip(1));
  }

  @override
  void dispose() {
    _disposed = true;
    _wifiChanges.close();
    _bluetoothChanges.close();
    _updateChanges.close();
    _updateStep?.cancel();
    _scanFound?.cancel();
    _scanEnd?.cancel();
    _libraryChanges.close();
    _spotifyChanges.close();
    _playFailures.close();
    _trackEnd?.cancel();
    _timerEnd?.cancel();
    _state.dispose();
    screenOn.dispose();
    status.dispose();
    timer.dispose();
  }

  // Software update.

  final _updateChanges = StreamController<void>.broadcast();

  @override
  Stream<void> get updateChanges => _updateChanges.stream;

  /// What [update] answers. Tests change it (then call [tellUpdate]).
  UpdateInfo updateInfo = const UpdateInfo(version: '0.1.0+77');

  /// What a check finds; null: up to date.
  AvailableUpdate? updateFound = const AvailableUpdate(
    version: '0.2.0+124',
    size: 187000000,
    notes: 'New learning games for letters.\nBluetooth reconnects faster.',
  );

  /// A check fails with this instead.
  UpdateError? updateCheckError;

  /// A check finds [updateFound], but it needs a setup from a computer.
  bool updateNeedsSetup = false;

  /// How an install ends. [UpdateResult.failed] ends with [updateFailsWith]
  /// before anything restarts.
  UpdateResult updateOutcome = UpdateResult.done;
  UpdateError updateFailsWith = UpdateError.signature;

  /// How long a check takes, a tenth of a download, and each of the nine
  /// things the updater says while it installs (ten when it goes back).
  Duration updateCheckTime = const Duration(milliseconds: 1200);
  Duration updateDownloadStep = const Duration(milliseconds: 400);
  Duration updateInstallStep = const Duration(seconds: 2);

  Timer? _updateStep;

  /// [updateInfo] changed.
  void tellUpdate([UpdateInfo? info]) {
    if (_disposed) return;
    if (info != null) updateInfo = info;
    if (!_updateChanges.isClosed) _updateChanges.add(null);
  }

  UpdateInfo _update(
    UpdatePhase phase, {
    double? progress,
    UpdateStep? step,
    UpdateError? error,
    UpdateNotice? notice,
    bool keepFound = true,
    String? version,
  }) => UpdateInfo(
    phase: phase,
    version: version ?? updateInfo.version,
    available: keepFound ? updateInfo.available : null,
    progress: progress,
    step: step,
    error: error,
    notice: notice ?? updateInfo.notice,
  );

  @override
  Future<UpdateInfo> update() async {
    await Future<void>.delayed(latency);
    return updateInfo;
  }

  @override
  Future<bool> checkForUpdate() async {
    await Future<void>.delayed(latency);
    final phase = updateInfo.phase;
    if (phase.locked || phase == UpdatePhase.downloading) return false;
    _updateStep?.cancel();
    tellUpdate(_update(UpdatePhase.checking, keepFound: false));
    _updateStep = Timer(updateCheckTime, () {
      final found = updateFound;
      if (updateCheckError case final error?) {
        tellUpdate(_update(UpdatePhase.failed, error: error));
      } else if (found == null) {
        tellUpdate(_update(UpdatePhase.upToDate));
      } else {
        tellUpdate(
          UpdateInfo(
            phase: updateNeedsSetup
                ? UpdatePhase.needsSetup
                : UpdatePhase.available,
            version: updateInfo.version,
            available: found,
            notice: updateInfo.notice,
          ),
        );
      }
    });
    return true;
  }

  @override
  Future<bool> installUpdate() async {
    await Future<void>.delayed(latency);
    if (updateInfo.phase != UpdatePhase.available) return false;
    var tenths = 0;
    tellUpdate(_update(UpdatePhase.downloading, progress: 0));
    // What the updater says as it goes, one every [updateInstallStep].
    const steps = [
      (UpdatePhase.verifying, UpdateStep.copy, 0.0),
      (UpdatePhase.verifying, UpdateStep.copy, 0.08),
      (UpdatePhase.installing, UpdateStep.unpack, 0.13),
      (UpdatePhase.installing, UpdateStep.unpack, 0.3),
      (UpdatePhase.installing, UpdateStep.link, 0.45),
      (UpdatePhase.installing, UpdateStep.link, 0.6),
      (UpdatePhase.restarting, UpdateStep.restart, 0.69),
      (UpdatePhase.restarting, UpdateStep.check, 0.75),
      (UpdatePhase.restarting, UpdateStep.check, 0.9),
    ];
    void installStep(int i) {
      // A refused release never gets past the check; one that doesn't
      // start goes back at the end.
      final refused = updateOutcome == UpdateResult.failed && i == 2;
      if (refused || i > steps.length) return _updateEnds();
      if (i == steps.length) {
        if (updateOutcome != UpdateResult.rolledBack) return _updateEnds();
        tellUpdate(_update(UpdatePhase.restarting, step: UpdateStep.rollback));
      } else {
        final (phase, step, progress) = steps[i];
        tellUpdate(_update(phase, step: step, progress: progress));
      }
      _updateStep = Timer(updateInstallStep, () => installStep(i + 1));
    }

    _updateStep?.cancel();
    _updateStep = Timer.periodic(updateDownloadStep, (t) {
      tenths++;
      if (tenths < 10) {
        tellUpdate(_update(UpdatePhase.downloading, progress: tenths / 10));
        return;
      }
      t.cancel();
      installStep(0);
    });
    return true;
  }

  void _updateEnds() {
    final version = updateInfo.available?.version;
    final done = updateOutcome == UpdateResult.done;
    if (done) updateFound = null;
    tellUpdate(
      _update(
        UpdatePhase.idle,
        keepFound: false,
        version: done ? version : null,
        notice: UpdateNotice(
          result: updateOutcome,
          version: version,
          error: switch (updateOutcome) {
            UpdateResult.done => null,
            UpdateResult.rolledBack => UpdateError.unhealthy,
            UpdateResult.failed => updateFailsWith,
          },
        ),
      ),
    );
  }

  @override
  Future<void> cancelUpdate() async {
    await Future<void>.delayed(latency);
    if (updateInfo.phase != UpdatePhase.downloading) return;
    _updateStep?.cancel();
    tellUpdate(_update(UpdatePhase.available));
  }

  @override
  Future<void> updateSeen() async {
    await Future<void>.delayed(latency);
    final u = updateInfo;
    tellUpdate(
      UpdateInfo(
        phase: u.phase,
        version: u.version,
        available: u.available,
        progress: u.progress,
        step: u.step,
        error: u.error,
      ),
    );
  }

  // Bluetooth.

  final _bluetoothChanges = StreamController<void>.broadcast();

  @override
  Stream<void> get bluetoothChanges => _bluetoothChanges.stream;

  /// On, nothing connected; two paired devices. A search finds three more
  /// after [bluetoothFindTime]. Tests change it.
  BluetoothInfo bluetoothInfo = const BluetoothInfo(
    enabled: true,
    available: true,
    devices: [
      BluetoothDevice(id: 'kids', name: 'Kids headphones'),
      BluetoothDevice(
        id: 'kitchen',
        name: 'Kitchen speaker',
        kind: BluetoothKind.speaker,
      ),
    ],
  );

  /// What a search finds, strongest first: one without a name, and a
  /// speaker that isn't in pairing mode the first time.
  List<BluetoothDevice> bluetoothFound = const [
    BluetoothDevice(id: 'grandpa', name: "Grandpa's headphones"),
    BluetoothDevice(
      id: 'party',
      name: 'Party box',
      kind: BluetoothKind.speaker,
    ),
    BluetoothDevice(id: 'anon'),
  ];

  /// Devices whose next connect fails, and why; each fails once.
  Map<String, BluetoothError> bluetoothFailOnce = {
    'party': BluetoothError.pairingMode,
  };

  /// How long a search takes to find [bluetoothFound], and to end.
  Duration bluetoothFindTime = const Duration(seconds: 2);
  Duration bluetoothScanTime = const Duration(seconds: 30);

  /// How long pairing, then connecting (or disconnecting) take.
  Duration bluetoothPairTime = const Duration(seconds: 1);
  Duration bluetoothConnectTime = const Duration(milliseconds: 1500);

  Timer? _scanFound, _scanEnd;

  void _setBluetooth(BluetoothInfo info) {
    if (_disposed) return;
    final connected = info.enabled && info.devices.any((d) => d.connected);
    final audio = connected ? AudioRoute.bluetooth : AudioRoute.speaker;
    // Connected first, as the service sorts them.
    final devices = [
      ...info.devices.where((d) => d.connected),
      ...info.devices.where((d) => !d.connected),
    ];
    bluetoothInfo = BluetoothInfo(
      enabled: info.enabled,
      available: info.available,
      scanning: info.scanning,
      audio: audio,
      devices: devices,
      nearby: info.nearby,
    );
    status.value = status.value.copyWith(audio: audio);
    if (!_bluetoothChanges.isClosed) _bluetoothChanges.add(null);
  }

  BluetoothInfo _bt({
    bool? enabled,
    bool? scanning,
    List<BluetoothDevice>? devices,
    List<BluetoothDevice>? nearby,
  }) {
    final b = bluetoothInfo;
    return BluetoothInfo(
      enabled: enabled ?? b.enabled,
      available: b.available,
      scanning: scanning ?? b.scanning,
      audio: b.audio,
      devices: devices ?? b.devices,
      nearby: nearby ?? b.nearby,
    );
  }

  /// [id]'s entry changed by [change], wherever it is.
  void _updateDevice(String id, BluetoothDevice Function(BluetoothDevice) f) {
    final b = bluetoothInfo;
    _setBluetooth(
      _bt(
        devices: [for (final d in b.devices) d.id == id ? f(d) : d],
        nearby: [for (final d in b.nearby) d.id == id ? f(d) : d],
      ),
    );
  }

  @override
  Future<BluetoothInfo> bluetooth() async {
    await Future<void>.delayed(latency);
    return bluetoothInfo;
  }

  @override
  Future<void> setBluetoothEnabled(bool on) async {
    await Future<void>.delayed(latency);
    if (on == bluetoothInfo.enabled) return;
    _scanFound?.cancel();
    _scanEnd?.cancel();
    _setBluetooth(
      _bt(
        enabled: on,
        scanning: false,
        devices: [
          for (final d in bluetoothInfo.devices)
            d.copyWith(connected: false, busy: () => null),
        ],
        nearby: const [],
      ),
    );
  }

  @override
  Future<bool> setBluetoothScan(bool on) async {
    await Future<void>.delayed(latency);
    if (!bluetoothInfo.enabled) return false;
    _scanFound?.cancel();
    _scanEnd?.cancel();
    if (!on) {
      if (bluetoothInfo.scanning) _setBluetooth(_bt(scanning: false));
      return true;
    }
    _setBluetooth(_bt(scanning: true));
    _scanFound = Timer(bluetoothFindTime, () {
      final paired = {for (final d in bluetoothInfo.devices) d.id};
      final busy = {
        for (final d in bluetoothInfo.nearby)
          if (d.busy != null || d.error != null) d.id: d,
      };
      _setBluetooth(
        _bt(
          nearby: [
            for (final d in bluetoothFound)
              if (!paired.contains(d.id)) busy[d.id] ?? d,
          ],
        ),
      );
    });
    _scanEnd = Timer(bluetoothScanTime, () {
      _scanFound?.cancel();
      _setBluetooth(_bt(scanning: false));
    });
    return true;
  }

  @override
  Future<bool> connectBluetooth(String id) async {
    await Future<void>.delayed(latency);
    final b = bluetoothInfo;
    if (!b.enabled) return false;
    final paired = b.devices.where((d) => d.id == id).firstOrNull;
    final near = b.nearby.where((d) => d.id == id).firstOrNull;
    if (paired == null && near == null) return false;
    final fail = bluetoothFailOnce.remove(id);
    if (near != null) {
      _updateDevice(
        id,
        (d) => d.copyWith(busy: () => BluetoothBusy.pairing, error: () => null),
      );
      await Future<void>.delayed(bluetoothPairTime);
      if (_disposed || !bluetoothInfo.enabled) return true;
      if (fail != null) {
        _updateDevice(
          id,
          (d) => d.copyWith(busy: () => null, error: () => fail),
        );
        return true;
      }
      // Paired: one of the devices now, at the top.
      _setBluetooth(
        _bt(
          devices: [
            near.copyWith(
              busy: () => BluetoothBusy.connecting,
              error: () => null,
            ),
            ...bluetoothInfo.devices,
          ],
          nearby: [
            for (final d in bluetoothInfo.nearby)
              if (d.id != id) d,
          ],
        ),
      );
    } else {
      _updateDevice(
        id,
        (d) =>
            d.copyWith(busy: () => BluetoothBusy.connecting, error: () => null),
      );
    }
    // One at a time: the other one goes.
    _setBluetooth(
      _bt(
        devices: [
          for (final d in bluetoothInfo.devices)
            d.id == id ? d : d.copyWith(connected: false),
        ],
      ),
    );
    await Future<void>.delayed(bluetoothConnectTime);
    if (_disposed || !bluetoothInfo.enabled) return true;
    if (!bluetoothInfo.devices.any((d) => d.id == id)) return true; // forgotten
    _updateDevice(
      id,
      (d) => d.copyWith(
        connected: fail == null,
        busy: () => null,
        error: () => fail,
      ),
    );
    return true;
  }

  @override
  Future<void> disconnectBluetooth(String id) async {
    await Future<void>.delayed(latency);
    _updateDevice(
      id,
      (d) => d.copyWith(busy: () => BluetoothBusy.disconnecting),
    );
    await Future<void>.delayed(bluetoothConnectTime ~/ 3);
    if (_disposed) return;
    _updateDevice(
      id,
      (d) => d.copyWith(connected: false, busy: () => null, error: () => null),
    );
  }

  @override
  Future<ForgetResult> forgetBluetooth(String id) async {
    await Future<void>.delayed(latency);
    if (!bluetoothInfo.devices.any((d) => d.id == id)) {
      return ForgetResult.failed;
    }
    _setBluetooth(
      _bt(
        devices: [
          for (final d in bluetoothInfo.devices)
            if (d.id != id) d,
        ],
      ),
    );
    return ForgetResult.done;
  }

  // The listening timer. No sounds: the fake plays none.

  /// How long a timer minute lasts; tests and `GPI_FAKE_FAST_TIMER` shorten
  /// it.
  Duration timerMinute = const Duration(minutes: 1);

  @override
  final ValueNotifier<ListenTimer> timer = ValueNotifier(const ListenTimer());

  TimerChoice timerChoice = (minutes: 20, mode: TimerMode.alarm);
  Timer? _timerEnd;

  bool get _locked => timer.value.phase == TimerPhase.locked;

  @override
  Future<TimerChoice> lastTimerChoice() async {
    await Future<void>.delayed(latency);
    return timerChoice;
  }

  @override
  Future<void> startTimer({
    required int minutes,
    required TimerMode mode,
  }) async {
    await Future<void>.delayed(latency);
    timerChoice = (minutes: minutes, mode: mode);
    _timerEnd?.cancel();
    final length = timerMinute * minutes;
    timer.value = ListenTimer(
      phase: TimerPhase.running,
      mode: mode,
      endsAt: DateTime.now().add(length),
    );
    _timerEnd = Timer(length, () {
      if (_disposed) return;
      if (_state.value.playing) _emit(playing: false);
      timer.value = ListenTimer(
        phase: mode == TimerMode.lock ? TimerPhase.locked : TimerPhase.done,
        mode: mode,
      );
    });
  }

  @override
  Future<void> cancelTimer() async {
    await Future<void>.delayed(latency);
    _timerEnd?.cancel();
    timer.value = ListenTimer(mode: timer.value.mode);
  }

  @override
  Future<void> dismissTimer() async {
    await Future<void>.delayed(latency);
    if (timer.value.phase == TimerPhase.done) {
      timer.value = ListenTimer(mode: timer.value.mode);
    }
  }
}
