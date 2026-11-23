import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'player_backend.dart';
import '../input/pad_action.dart';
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
  final _screenOn = ValueNotifier(true);
  final _status = ValueNotifier(const DeviceStatus.unknown());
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
        _state.value = PlayerState(
          itemId: msg['itemId'] as String?,
          trackIndex: msg['trackIndex']! as int,
          trackCount: msg['trackCount']! as int,
          trackTitle: msg['trackTitle']! as String,
          position: _seconds(msg['position']),
          duration: _seconds(msg['duration']),
          playing: msg['playing']! as bool,
          receivedAt: DateTime.now(),
        );
      case 'library':
        _libraryChanges.add(null);
      case 'screen':
        _screenOn.value = msg['on']! as bool;
      case 'status':
        _status.value = DeviceStatus(
          wifi: WifiState.values.asNameMap()[msg['wifi']] ?? WifiState.off,
          bars: msg['bars'] as int? ?? 0,
          clockSet: msg['clock'] as bool? ?? false,
        );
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

  static Duration _seconds(Object? v) =>
      Duration(milliseconds: ((v! as num) * 1000).round());

  void _send(Map<String, Object?> msg) => _ws?.add(jsonEncode(msg));

  /// Waits for the service while it starts (the splash screen covers this).
  @override
  Future<List<LibraryItem>> library() async {
    for (var attempt = 0; ; attempt++) {
      try {
        final req = await _http.getUrl(base.replace(path: '/api/library'));
        final resp = await req.close();
        if (resp.statusCode != 200) throw HttpException('${resp.statusCode}');
        final body = await resp.transform(utf8.decoder).join();
        return [
          for (final i in jsonDecode(body) as List<Object?>)
            _item(i! as Map<String, Object?>),
        ];
      } on Object catch (e) {
        if (attempt % 10 == 0) debugPrint('library: $e');
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
  }

  LibraryItem _item(Map<String, Object?> j) {
    final cover = j['cover'] as String?;
    return LibraryItem(
      id: j['id']! as String,
      title: j['title']! as String,
      kind: j['kind'] == 'audiobook' ? ItemKind.audiobook : ItemKind.album,
      trackCount: j['trackCount']! as int,
      coverUrl: cover == null ? null : base.resolve(cover).toString(),
      color: _colorFor(j['id']! as String),
      resumeTrack: j['resumeTrack'] as int? ?? 0,
      resumeTrackTitle: j['resumeTrackTitle'] as String? ?? '',
      resumePosition: _seconds(j['resumePosition'] ?? 0),
    );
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
  Future<void> play(String itemId) async =>
      _send({'type': 'play', 'itemId': itemId});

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
    _state.dispose();
    _screenOn.dispose();
    _status.dispose();
  }
}
