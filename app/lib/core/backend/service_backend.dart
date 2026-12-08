import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'player_backend.dart';
import '../input/pad_action.dart';
import '../telemetry/faro_setup.dart';
import 'models.dart';

/// Client for the device service's loopback API (`service/gpi_service/api.py`).
/// Reconnects on its own, so a service restart doesn't need a UI restart.
class ServiceBackend implements PlayerBackend {
  ServiceBackend({Uri? base})
    : base = base ?? Uri.parse('http://127.0.0.1:8765') {
    _connect();
  }

  final Uri base;
  final _state = ValueNotifier(PlayerState.idle());
  final _buttons = StreamController<PadEvent>.broadcast();
  final _libraryChanges = StreamController<void>.broadcast();
  final _wifiChanges = StreamController<void>.broadcast();
  final _bluetoothChanges = StreamController<void>.broadcast();
  final _updateChanges = StreamController<void>.broadcast();
  final _spotifyChanges = StreamController<void>.broadcast();
  final _playFailures = StreamController<PlayFailure>.broadcast();
  final _screenOn = ValueNotifier(true);
  final _status = ValueNotifier(const DeviceStatus.unknown());
  final _timer = ValueNotifier(const ListenTimer());
  final _http = HttpClient()..connectionTimeout = const Duration(seconds: 2);
  WebSocket? _ws;
  Timer? _retry;
  var _closed = false;

  @override
  ValueListenable<PlayerState> get state => _state;

  @override
  Stream<PadEvent> get buttons => _buttons.stream;

  @override
  Stream<void> get libraryChanges => _libraryChanges.stream;

  @override
  ValueListenable<bool> get screenOn => _screenOn;

  @override
  ValueListenable<DeviceStatus> get status => _status;

  @override
  ValueListenable<ListenTimer> get timer => _timer;

  Future<void> _connect() async {
    if (_closed) return;
    try {
      final ws = await WebSocket.connect(
        base.replace(scheme: 'ws', path: '/api/ws').toString(),
      );
      _ws = ws;
      ws.listen(_onMessage, onDone: _reconnect, onError: (_) => _reconnect());
    } on Object catch (e) {
      debugPrint('service: $e');
      _reconnect();
    }
  }

  void _reconnect() {
    _ws = null;
    if (_closed || (_retry?.isActive ?? false)) return;
    _retry = Timer(const Duration(seconds: 1), _connect);
  }

  void _onMessage(Object? data) {
    final msg = jsonDecode(data! as String) as Map<String, Object?>;
    switch (msg['type']) {
      case 'state':
        // The service counts a starting item as playing; here it plays
        // once it is heard.
        final starting = msg['starting'] as bool? ?? false;
        _state.value = PlayerState(
          itemId: msg['itemId'] as String?,
          trackIndex: msg['trackIndex']! as int,
          trackCount: msg['trackCount']! as int,
          trackTitle: msg['trackTitle']! as String,
          position: _seconds(msg['position']),
          duration: _seconds(msg['duration']),
          playing: msg['playing']! as bool && !starting,
          starting: starting,
          receivedAt: DateTime.now(),
        );
      case 'library':
        _libraryChanges.add(null);
      case 'wifi':
        _wifiChanges.add(null);
      case 'bluetooth':
        _bluetoothChanges.add(null);
      case 'update':
        _updateChanges.add(null);
      case 'spotify':
        _spotifyChanges.add(null);
      case 'playFailed':
        _playFailures.add((
          itemId: msg['itemId']! as String,
          reason: msg['reason'] == 'offline'
              ? PlayFailReason.offline
              : PlayFailReason.unavailable,
        ));
      case 'screen':
        _screenOn.value = msg['on']! as bool;
      case 'status':
        _status.value = DeviceStatus(
          wifi: WifiState.values.asNameMap()[msg['wifi']] ?? WifiState.off,
          bars: msg['bars'] as int? ?? 0,
          clockSet: msg['clock'] as bool? ?? false,
          audio: _audio(msg['audio']),
          utcOffset: msg['utcOffset'] as int?,
        );
      case 'timer':
        _timer.value = _listenTimer(msg);
      case 'button':
        final action = PadAction.values.asNameMap()[msg['action']];
        if (action != null) {
          _buttons.add((
            action: action,
            pressed: msg['pressed'] as bool? ?? true,
          ));
        }
    }
  }

  static AudioRoute _audio(Object? v) =>
      v == 'bluetooth' ? AudioRoute.bluetooth : AudioRoute.speaker;

  static Duration _seconds(Object? v) =>
      Duration(milliseconds: ((v! as num) * 1000).round());

  void _send(Map<String, Object?> msg) {
    final ws = _ws;
    if (ws == null) return;
    final traceparent = commandTraceparent(msg['type']! as String);
    ws.add(jsonEncode({...msg, 'traceparent': ?traceparent}));
  }

  /// Waits for the service while it starts (the splash screen covers this).
  @override
  Future<Library> library() async {
    for (var attempt = 0; ; attempt++) {
      try {
        // A service without /api/series still has a library: its series
        // then show their first episode's cover.
        final (items, series) = await (
          _getList('/api/library'),
          _getList('/api/series', orEmpty: true),
        ).wait;
        return Library(
          items: [for (final i in items) _item(i! as Map<String, Object?>)],
          series: [for (final s in series) _series(s! as Map<String, Object?>)],
        );
      } on Object catch (e) {
        if (attempt % 10 == 0) debugPrint('library: $e');
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
  }

  Future<List<Object?>> _getList(String path, {bool orEmpty = false}) async {
    final req = await _http.getUrl(base.replace(path: path));
    final resp = await req.close();
    final body = await resp.transform(utf8.decoder).join();
    if (resp.statusCode == HttpStatus.notFound && orEmpty) return const [];
    if (resp.statusCode != 200) {
      throw HttpException('$path: ${resp.statusCode}');
    }
    return jsonDecode(body) as List<Object?>;
  }

  static ItemKind _kind(Object? kind) =>
      kind == 'audiobook' ? ItemKind.audiobook : ItemKind.album;

  String? _url(Object? path) =>
      path == null ? null : base.resolve(path as String).toString();

  LibraryItem _item(Map<String, Object?> j) {
    final series = (j['series'] as String?)?.trim() ?? '';
    final lastPlayed = j['lastPlayed'] as num?;
    return LibraryItem(
      id: j['id']! as String,
      title: j['title']! as String,
      kind: _kind(j['kind']),
      trackCount: j['trackCount']! as int,
      source: j['source'] == 'spotify' ? ItemSource.spotify : ItemSource.local,
      series: series.isEmpty ? null : series,
      lastPlayed: lastPlayed == null || lastPlayed <= 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch((lastPlayed * 1000).round()),
      coverUrl: _url(j['cover']),
      color: _colorFor(j['id']! as String),
      resumeTrack: j['resumeTrack'] as int? ?? 0,
      resumeTrackTitle: j['resumeTrackTitle'] as String? ?? '',
      resumePosition: _seconds(j['resumePosition'] ?? 0),
    );
  }

  Series _series(Map<String, Object?> j) => Series(
    name: j['name']! as String,
    kind: _kind(j['kind']),
    coverUrl: _url(j['cover']),
    color: _colorFor(j['name']! as String),
  );

  @override
  Stream<void> get spotifyChanges => _spotifyChanges.stream;

  @override
  Stream<PlayFailure> get playFailures => _playFailures.stream;

  @override
  Future<SpotifyInfo> spotify() async {
    final j = await _getJson('/api/spotify');
    if (j == null) return const SpotifyInfo(); // a service without Spotify
    return SpotifyInfo(
      enabled: j['enabled'] as bool? ?? false,
      available: j['available'] as bool? ?? false,
      playing: switch (j['playing']) {
        final Map<String, Object?> p => SpotifyPlaying(
          uri: p['uri'] as String? ?? '',
          title: p['title'] as String? ?? '',
          saveable: p['saveable'] as bool? ?? false,
          kind: _kind(p['kind']),
          trackTitle: p['trackTitle'] as String? ?? '',
          artist: p['artist'] as String? ?? '',
          coverUrl: p['cover'] as String?,
          playing: p['playing'] as bool? ?? false,
          itemId: p['itemId'] as String?,
        ),
        _ => null,
      },
    );
  }

  @override
  Future<String> saveSpotify({required ItemKind kind, String? series}) async {
    Object? answer;
    try {
      final req = await _http.postUrl(base.replace(path: '/api/spotify/save'));
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'kind': kind == ItemKind.audiobook ? 'audiobook' : 'album',
          'series': series,
        }),
      );
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();
      answer = body.isEmpty ? null : jsonDecode(body);
    } on Object catch (e) {
      debugPrint('spotify save: $e');
      throw const SpotifySaveException(SpotifySaveError.failed);
    }
    // 201 {"id"}, or an error {"code", "id"?}: already saved has the id.
    if (answer case {'id': final String id}) return id;
    final code = answer is Map<String, Object?> ? answer['code'] : null;
    throw SpotifySaveException(switch (code) {
      'nothing_playing' => SpotifySaveError.nothingPlaying,
      'unavailable' => SpotifySaveError.unavailable,
      _ => SpotifySaveError.failed,
    });
  }

  @override
  Future<UploadInfo> uploadInfo() async {
    final req = await _http.getUrl(base.replace(path: '/api/upload'));
    final resp = await req.close();
    final body = await resp.transform(utf8.decoder).join();
    if (resp.statusCode != 200) throw HttpException('${resp.statusCode}');
    final j = jsonDecode(body) as Map<String, Object?>;
    return UploadInfo(
      url: j['url'] as String?,
      address: j['address']! as String,
      code: j['code']! as String,
      wifiUrl: j['wifiUrl'] as String?,
      wifiAddress: j['wifiAddress'] as String? ?? '',
    );
  }

  @override
  Future<void> resetUploadCode() async {
    final req = await _http.postUrl(base.replace(path: '/api/upload/reset'));
    final resp = await req.close();
    await resp.drain<void>();
    if (resp.statusCode >= 300) throw HttpException('${resp.statusCode}');
  }

  @override
  Future<String?> theme() => _setting('theme');

  @override
  Future<void> setTheme(String name) => _setSetting('theme', name);

  @override
  Future<String?> learnProgress() async =>
      (await _getJson('/api/learn/progress'))?['progress'] as String?;

  @override
  Future<void> setLearnProgress(String json) =>
      _post('/api/learn/progress', {'progress': json});

  // Answers once the clips are said, or cut by the next call.
  @override
  Future<void> say(List<String> clips, {required String language}) =>
      _post('/api/learn/say', {'clips': clips, 'language': language});

  @override
  Future<String?> language() => _setting('language');

  @override
  Future<void> setLanguage(String code) => _setSetting('language', code);

  @override
  Future<int?> screenSleep() async =>
      (await _getJson('/api/screen-sleep'))?['seconds'] as int?;

  @override
  Future<void> setScreenSleep(int seconds) =>
      _post('/api/screen-sleep', {'seconds': seconds});

  @override
  Future<VolumeLimits?> volumeLimits() async {
    final j = await _getJson('/api/max-volume');
    if (j == null) return null;
    const fallback = VolumeLimits();
    final active = j['active'] == 'headphones'
        ? VolumeOutput.headphones
        : VolumeOutput.speaker;
    return VolumeLimits(
      active: active,
      speaker: j['speaker'] as int? ?? fallback.speaker,
      headphones: j['headphones'] as int? ?? fallback.headphones,
      bluetooth: j['bluetooth'] as int? ?? fallback.bluetooth,
      inUse: VolumeOutput.values.asNameMap()[j['inUse']] ?? active,
    );
  }

  @override
  Future<void> setVolumeLimits(VolumeLimits limits) =>
      _post('/api/max-volume', {
        'active': limits.active.name,
        'speaker': limits.speaker,
        'headphones': limits.headphones,
        'bluetooth': limits.bluetooth,
      });

  @override
  Future<ParentPinState> parentPin() async {
    final j = await _getJson('/api/parent-pin');
    // A service without the PIN yet: nothing to ask, no way to set one.
    if (j == null) return const ParentPinState(isSet: false);
    return ParentPinState(
      isSet: j['set'] as bool? ?? false,
      wait: j['wait'] as int? ?? 0,
    );
  }

  @override
  Future<ParentPinState> checkParentPin(String pin) =>
      _pinAnswer('/api/parent-pin/check', {'pin': pin});

  @override
  Future<ParentPinState> setParentPin(String pin, {String? current}) =>
      _pinAnswer('/api/parent-pin', {'pin': pin, 'current': ?current});

  Future<ParentPinState> _pinAnswer(
    String path,
    Map<String, Object?> body,
  ) async {
    final req = await _http.postUrl(base.replace(path: path));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(body));
    final resp = await req.close();
    final text = await resp.transform(utf8.decoder).join();
    if (resp.statusCode != 200) throw HttpException('${resp.statusCode}');
    final j = jsonDecode(text) as Map<String, Object?>;
    return ParentPinState(
      ok: j['ok'] as bool? ?? false,
      wait: j['wait'] as int? ?? 0,
    );
  }

  // A service from before the setup existed was set up by hand.
  @override
  Future<bool> setupDone() async =>
      (await _getJson('/api/setup'))?['done'] as bool? ?? true;

  @override
  Future<void> setSetupDone(bool done) => _post('/api/setup', {'done': done});

  @override
  Future<TimeZoneInfo> timeZone() async {
    final j = await _getJson('/api/timezone');
    if (j == null) throw const HttpException('no time zones');
    return TimeZoneInfo(
      zone: j['zone'] as String?,
      guess: j['guess']! as String,
      zones: [
        for (final z in (j['zones']! as List).cast<Map<String, Object?>>())
          TimeZoneChoice(
            id: z['id']! as String,
            city: z['city']! as String,
            offset: z['offset']! as int,
          ),
      ],
    );
  }

  @override
  Future<void> setTimeZone(String id) => _post('/api/timezone', {'zone': id});

  @override
  Stream<void> get wifiChanges => _wifiChanges.stream;

  @override
  Future<WifiInfo> wifi() async {
    final j = await _getJson('/api/wifi');
    if (j == null) return const WifiInfo(); // a service without Wi-Fi
    return WifiInfo(
      enabled: j['enabled'] as bool? ?? true,
      link: WifiLink.values.asNameMap()[j['state']] ?? WifiLink.unavailable,
      network: j['network'] as String?,
      connectingTo: j['connectingTo'] as String?,
      saved: [
        for (final n
            in (j['saved'] as List<Object?>? ?? const [])
                .cast<Map<String, Object?>>())
          SavedNetwork(
            id: n['id']! as String,
            name: n['name']! as String,
            current: n['current'] as bool? ?? false,
            connecting: n['connecting'] as bool? ?? false,
            inRange: n['inRange'] as bool? ?? false,
            bars: n['bars'] as int? ?? 0,
            secure: n['secure'] as bool? ?? true,
            neverConnected: n['neverConnected'] as bool? ?? false,
            error: _wifiError(n['error']),
          ),
      ],
      nearby: [
        for (final n
            in (j['nearby'] as List<Object?>? ?? const [])
                .cast<Map<String, Object?>>())
          NearbyNetwork(
            ssid: n['ssid']! as String,
            bars: n['bars'] as int? ?? 0,
            secure: n['secure'] as bool? ?? true,
            enterprise: n['enterprise'] as bool? ?? false,
          ),
      ],
      adding: switch (j['adding']) {
        final Map<String, Object?> a => AddingNetwork(
          ssid: a['ssid']! as String,
          state:
              AddingState.values.asNameMap()[a['state']] ?? AddingState.waiting,
          error: _wifiError(a['error']),
          hotspot: switch (a['hotspot']) {
            final Map<String, Object?> h => Hotspot(
              ssid: h['ssid']! as String,
              password: h['password']! as String,
              joined: h['joined'] as bool? ?? false,
            ),
            _ => null,
          },
        ),
        _ => null,
      },
    );
  }

  static WifiError? _wifiError(Object? code) => switch (code) {
    'wrong_password' => WifiError.wrongPassword,
    'not_found' => WifiError.notFound,
    'timeout' => WifiError.timeout,
    null => null,
    _ => WifiError.failed,
  };

  @override
  Future<void> setWifiEnabled(bool on) =>
      _post('/api/wifi/enabled', {'on': on});

  @override
  Future<void> scanWifi() => _post('/api/wifi/scan', const {});

  @override
  Future<bool> connectWifi({String? id, String? ssid}) async {
    final req = await _http.postUrl(base.replace(path: '/api/wifi/connect'));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode({'id': ?id, 'ssid': ?ssid}));
    final resp = await req.close();
    await resp.drain<void>();
    if (resp.statusCode == HttpStatus.conflict) return false;
    if (resp.statusCode >= 300) throw HttpException('${resp.statusCode}');
    return true;
  }

  @override
  Future<ForgetResult> forgetWifi(String id) async {
    final req = await _http.deleteUrl(
      base.replace(path: '/api/wifi/networks/${Uri.encodeComponent(id)}'),
    );
    final resp = await req.close();
    await resp.drain<void>();
    return switch (resp.statusCode) {
      204 => ForgetResult.done,
      _ => ForgetResult.failed,
    };
  }

  @override
  Future<bool> startAddingWifi(String ssid) async {
    final req = await _http.postUrl(base.replace(path: '/api/wifi/add'));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode({'ssid': ssid}));
    final resp = await req.close();
    await resp.drain<void>();
    if (resp.statusCode == 404 || resp.statusCode == 409) return false;
    if (resp.statusCode >= 300) throw HttpException('${resp.statusCode}');
    return true;
  }

  @override
  Future<bool> setWifiHotspot(bool on) async {
    final req = await _http.postUrl(base.replace(path: '/api/wifi/hotspot'));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode({'on': on}));
    final resp = await req.close();
    await resp.drain<void>();
    if (resp.statusCode == 409) return false;
    if (resp.statusCode >= 300) throw HttpException('${resp.statusCode}');
    return true;
  }

  @override
  Future<void> stopAddingWifi() async {
    final req = await _http.deleteUrl(base.replace(path: '/api/wifi/add'));
    final resp = await req.close();
    await resp.drain<void>();
  }

  @override
  Stream<void> get bluetoothChanges => _bluetoothChanges.stream;

  @override
  Future<BluetoothInfo> bluetooth() async {
    final j = await _getJson('/api/bluetooth');
    if (j == null) return const BluetoothInfo(); // a service without it
    List<BluetoothDevice> devices(Object? list) => [
      for (final d
          in (list as List<Object?>? ?? const []).cast<Map<String, Object?>>())
        BluetoothDevice(
          id: d['id']! as String,
          name: switch (d['name']) {
            final String n when n.trim().isNotEmpty => n.trim(),
            _ => null,
          },
          kind: d['kind'] == 'speaker'
              ? BluetoothKind.speaker
              : BluetoothKind.headphones,
          connected: d['connected'] as bool? ?? false,
          busy: BluetoothBusy.values.asNameMap()[d['busy']],
          error: switch (d['error']) {
            null => null,
            'not_found' => BluetoothError.notFound,
            'pairing_mode' => BluetoothError.pairingMode,
            'paired_elsewhere' => BluetoothError.pairedElsewhere,
            'not_audio' => BluetoothError.notAudio,
            _ => BluetoothError.failed,
          },
        ),
    ];
    return BluetoothInfo(
      enabled: j['enabled'] as bool? ?? false,
      available: j['available'] as bool? ?? false,
      scanning: j['scanning'] as bool? ?? false,
      audio: _audio(j['audio']),
      devices: devices(j['devices']),
      nearby: devices(j['nearby']),
    );
  }

  @override
  Future<void> setBluetoothEnabled(bool on) =>
      _post('/api/bluetooth/enabled', {'on': on});

  @override
  Future<bool> setBluetoothScan(bool on) =>
      _postOk('/api/bluetooth/scan', {'on': on});

  @override
  Future<bool> connectBluetooth(String id) =>
      _postOk('/api/bluetooth/connect', {'id': id});

  @override
  Future<void> disconnectBluetooth(String id) =>
      _post('/api/bluetooth/disconnect', {'id': id});

  @override
  Future<ForgetResult> forgetBluetooth(String id) async {
    final req = await _http.deleteUrl(
      base.replace(path: '/api/bluetooth/devices/${Uri.encodeComponent(id)}'),
    );
    final resp = await req.close();
    await resp.drain<void>();
    return resp.statusCode == 204 ? ForgetResult.done : ForgetResult.failed;
  }

  @override
  Stream<void> get updateChanges => _updateChanges.stream;

  @override
  Future<UpdateInfo> update() async {
    final j = await _getJson('/api/update');
    // A service without it: nothing to update with.
    if (j == null) {
      return const UpdateInfo(
        phase: UpdatePhase.failed,
        error: UpdateError.needsSetup,
      );
    }
    final available = j['available'] as Map<String, Object?>?;
    final notice = j['notice'] as Map<String, Object?>?;
    final phase =
        UpdatePhase.values.asNameMap()[j['state']] ?? UpdatePhase.idle;
    return UpdateInfo(
      phase: phase,
      version: j['version'] as String?,
      available: available?['version'] is String
          ? AvailableUpdate(
              version: available!['version']! as String,
              size: available['size'] as int?,
              notes: available['notes'] as String? ?? '',
            )
          : null,
      progress: (j['progress'] as num?)?.toDouble(),
      step: UpdateStep.values.asNameMap()[j['step']],
      error: phase == UpdatePhase.failed ? _updateError(j['error']) : null,
      notice: notice == null
          ? null
          : UpdateNotice(
              result:
                  UpdateResult.values.asNameMap()[notice['result']] ??
                  UpdateResult.failed,
              version: notice['version'] as String?,
              error: notice['error'] == null
                  ? null
                  : _updateError(notice['error']),
            ),
    );
  }

  static UpdateError _updateError(Object? code) => switch (code) {
    'offline' => UpdateError.offline,
    'unreachable' => UpdateError.unreachable,
    'signature' => UpdateError.signature,
    'power' => UpdateError.power,
    'disk' => UpdateError.disk,
    'checksum' => UpdateError.checksum,
    'needs_setup' => UpdateError.needsSetup,
    'interrupted' => UpdateError.interrupted,
    'unhealthy' => UpdateError.unhealthy,
    // bad_package, older, missing: nothing a parent can do about them.
    _ => UpdateError.failed,
  };

  @override
  Future<bool> checkForUpdate() => _postOk('/api/update/check', const {});

  @override
  Future<bool> installUpdate() => _postOk('/api/update/install', const {});

  @override
  Future<void> cancelUpdate() => _post('/api/update/cancel', const {});

  @override
  Future<void> updateSeen() => _post('/api/update/seen', const {});

  /// POSTs [body]; false when the service says no (404, 409).
  Future<bool> _postOk(String path, Map<String, Object?> body) async {
    final req = await _http.postUrl(base.replace(path: path));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(body));
    final resp = await req.close();
    await resp.drain<void>();
    if (resp.statusCode == 404 || resp.statusCode == 409) return false;
    if (resp.statusCode >= 300) throw HttpException('${resp.statusCode}');
    return true;
  }

  @override
  Future<DeviceInfo> deviceInfo() async {
    final req = await _http.getUrl(base.replace(path: '/api/device'));
    final resp = await req.close();
    final body = await resp.transform(utf8.decoder).join();
    if (resp.statusCode != 200) throw HttpException('${resp.statusCode}');
    final j = jsonDecode(body) as Map<String, Object?>;
    final uptime = j['uptime'] as num?;
    return DeviceInfo(
      storageFree: (j['storageFree'] as num?)?.toInt(),
      storageTotal: (j['storageTotal'] as num?)?.toInt(),
      memoryFree: (j['memoryFree'] as num?)?.toInt(),
      memoryTotal: (j['memoryTotal'] as num?)?.toInt(),
      temperature: (j['temperature'] as num?)?.toDouble(),
      power: PowerState.values.asNameMap()[j['power']],
      wifiConnected: j['wifiConnected'] as bool?,
      wifi: j['wifi'] as String?,
      address: j['address'] as String?,
      uptime: uptime == null ? null : Duration(seconds: uptime.toInt()),
      version: j['version'] as String?,
    );
  }

  Future<String?> _setting(String key) async =>
      (await _getJson('/api/$key'))?[key] as String?;

  Future<void> _setSetting(String key, String value) =>
      _post('/api/$key', {key: value});

  /// `GET <path>` → a JSON object. At boot the UI may start before the
  /// service listens: keeps trying for a while, as library() does. A
  /// service without the setting says 404: null.
  Future<Map<String, Object?>?> _getJson(String path) async {
    for (var attempt = 1; ; attempt++) {
      try {
        final req = await _http.getUrl(base.replace(path: path));
        final resp = await req.close();
        final body = await resp.transform(utf8.decoder).join();
        if (resp.statusCode == HttpStatus.notFound) return null;
        // An answer, just a bad one: not worth waiting for.
        if (resp.statusCode != 200) throw StateError('${resp.statusCode}');
        return jsonDecode(body) as Map<String, Object?>;
      } on IOException catch (e) {
        // Not answering yet: refused, or reset while starting.
        if (attempt >= 20) rethrow;
        if (attempt == 1) debugPrint('$path: $e');
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
  }

  static ListenTimer _listenTimer(Map<String, Object?> j) {
    final left = j['left'] as num?;
    return ListenTimer(
      phase: TimerPhase.values.asNameMap()[j['state']] ?? TimerPhase.off,
      mode: _timerMode(j['mode']),
      endsAt: left == null
          ? null
          : DateTime.now().add(Duration(milliseconds: (left * 1000).round())),
    );
  }

  static TimerMode _timerMode(Object? mode) =>
      mode == 'lock' ? TimerMode.lock : TimerMode.alarm;

  @override
  Future<TimerChoice> lastTimerChoice() async {
    final j = await _getJson('/api/timer');
    return (
      minutes: j?['minutes'] as int? ?? 20,
      mode: _timerMode(j?['lastMode']),
    );
  }

  // The WebSocket brings the new state.
  @override
  Future<void> startTimer({required int minutes, required TimerMode mode}) =>
      _post('/api/timer', {'minutes': minutes, 'mode': mode.name});

  @override
  Future<void> cancelTimer() async {
    final req = await _http.deleteUrl(base.replace(path: '/api/timer'));
    final resp = await req.close();
    await resp.drain<void>();
    if (resp.statusCode >= 300) throw HttpException('${resp.statusCode}');
  }

  @override
  Future<void> dismissTimer() => _post('/api/timer/dismiss', const {});

  /// `POST <path>` with [body] as JSON.
  Future<void> _post(String path, Map<String, Object?> body) async {
    final req = await _http.postUrl(base.replace(path: path));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(body));
    final resp = await req.close();
    await resp.drain<void>();
    if (resp.statusCode >= 300) throw HttpException('${resp.statusCode}');
  }

  @override
  Future<void> setUploadOpen(bool open) async {
    final req = await _http.postUrl(base.replace(path: '/api/upload/open'));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode({'open': open}));
    final resp = await req.close();
    await resp.drain<void>();
    if (resp.statusCode >= 300) throw HttpException('${resp.statusCode}');
  }

  /// Stable placeholder colour for items without a cover.
  static int _colorFor(String id) {
    const colors = [
      0xffe07a5f,
      0xff3d7a5c,
      0xffd1495b,
      0xff3d405b,
      0xff81b29a,
      0xff4a6fa5,
    ];
    return colors[id.codeUnits.fold(0, (a, c) => a + c) % colors.length];
  }

  @override
  Future<List<Track>> tracks(String itemId) async {
    final list = await _getList(
      '/api/items/${Uri.encodeComponent(itemId)}/tracks',
    );
    return [
      for (final t in list.cast<Map<String, Object?>>())
        Track(title: t['title']! as String, duration: _seconds(t['duration'])),
    ];
  }

  @override
  Future<void> play(String itemId, {int? track}) async =>
      _send({'type': 'play', 'itemId': itemId, 'track': ?track});

  @override
  Future<void> togglePause() async => _send({'type': 'toggle'});

  @override
  Future<void> nextTrack() async => _send({'type': 'next'});

  @override
  Future<void> seekBy(Duration delta) async =>
      _send({'type': 'seek', 'by': delta.inMilliseconds / 1000});

  @override
  Future<void> previousTrack() async => _send({'type': 'prev'});

  @override
  void dispose() {
    _closed = true;
    _retry?.cancel();
    _ws?.close();
    _http.close(force: true);
    _buttons.close();
    _libraryChanges.close();
    _wifiChanges.close();
    _bluetoothChanges.close();
    _updateChanges.close();
    _spotifyChanges.close();
    _playFailures.close();
    _state.dispose();
    _screenOn.dispose();
    _status.dispose();
    _timer.dispose();
  }
}
