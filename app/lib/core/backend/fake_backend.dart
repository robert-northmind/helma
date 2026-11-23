import 'dart:async';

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
}

/// In-memory backend for the Mac. Keeps resume positions per item, starts
/// paused with nothing loaded (never autoplays), and only uses a timer for
/// the end of the current track.
class FakeBackend implements PlayerBackend {
  FakeBackend({this.latency = const Duration(milliseconds: 30)});

  final Duration latency;

  static final List<_FakeItem> _items = [
    _album('songs', 'Morning Songs', 0xffe07a5f, 8, 150),
    _book('fox', 'The Brave Little Fox', 0xff3d7a5c, 12, 540),
    _album('animals', 'Animal Sounds', 0xfff2cc8f, 10, 95),
    _book('moon', 'A Trip to the Moon', 0xff3d405b, 6, 900),
    _album('lullabies', 'Lullabies', 0xff81b29a, 9, 180),
    _album('dance', 'Dance Party', 0xffd1495b, 11, 165),
  ];

  static _FakeItem _album(
    String id,
    String t,
    int c,
    int n,
    int secs,
  ) => _FakeItem(
    LibraryItem(
      id: id,
      title: t,
      kind: ItemKind.album,
      trackCount: n,
      color: c,
    ),
    [for (var i = 1; i <= n; i++) ('Song $i', Duration(seconds: secs + i * 7))],
  );

  static _FakeItem _book(String id, String t, int c, int n, int secs) =>
      _FakeItem(
        LibraryItem(
          id: id,
          title: t,
          kind: ItemKind.audiobook,
          trackCount: n,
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

  @override
  Stream<void> get libraryChanges => const Stream.empty();

  /// The Mac has no service to put the screen to sleep; tests set it.
  @override
  final ValueNotifier<bool> screenOn = ValueNotifier(true);

  /// Connected with good signal, clock set; tests change it.
  @override
  final ValueNotifier<DeviceStatus> status = ValueNotifier(
    const DeviceStatus(wifi: WifiState.connected, bars: 3, clockSet: true),
  );

  @override
  Future<List<LibraryItem>> library() async {
    await Future<void>.delayed(latency);
    _saveResume();
    return [
      for (final i in _items)
        if (_resume[i.item.id] case final r?)
          i.item.withResume(r.track, i.tracks[r.track].$1, r.position)
        else
          i.item.withResume(0, i.tracks.first.$1, Duration.zero),
    ];
  }

  @override
  Future<void> play(String itemId) async {
    await Future<void>.delayed(latency);
    final s = _state.value;
    if (s.itemId == itemId) {
      if (!s.playing) _emit(playing: true);
      return;
    }
    _saveResume();
    final r = _resume[itemId] ?? _Resume();
    _load(itemId, r.track, r.position, playing: true);
  }

  @override
  Future<void> togglePause() async {
    await Future<void>.delayed(latency);
    if (_state.value.itemId == null) return;
    _emit(playing: !_state.value.playing);
  }

  @override
  Future<void> nextTrack() async {
    await Future<void>.delayed(latency);
    _skip(1);
  }

  @override
  Future<void> seekBy(Duration delta) async {
    await Future<void>.delayed(latency);
    final s = _state.value;
    if (s.itemId == null) return;
    var pos = s.positionAt(DateTime.now()) + delta;
    if (pos < Duration.zero) pos = Duration.zero;
    final last = s.duration - const Duration(seconds: 1);
    if (pos > last) pos = last;
    _load(s.itemId!, s.trackIndex, pos, playing: s.playing);
  }

  @override
  Future<void> previousTrack() async {
    await Future<void>.delayed(latency);
    final s = _state.value;
    if (s.itemId == null) return;
    if (s.positionAt(DateTime.now()) > const Duration(seconds: 3) ||
        s.trackIndex == 0) {
      _load(s.itemId!, s.trackIndex, Duration.zero, playing: s.playing);
    } else {
      _skip(-1);
    }
  }

  void _skip(int delta) {
    final s = _state.value;
    if (s.itemId == null) return;
    final next = s.trackIndex + delta;
    if (next >= s.trackCount) {
      // End of the item: rewind to the first track and stop.
      _load(s.itemId!, 0, Duration.zero, playing: false);
      return;
    }
    _load(
      s.itemId!,
      next.clamp(0, s.trackCount - 1),
      Duration.zero,
      playing: s.playing,
    );
  }

  void _load(String itemId, int track, Duration pos, {required bool playing}) {
    final item = _items.firstWhere((i) => i.item.id == itemId);
    final (title, duration) = item.tracks[track];
    _state.value = PlayerState(
      itemId: itemId,
      trackIndex: track,
      trackCount: item.tracks.length,
      trackTitle: title,
      position: pos,
      duration: duration,
      playing: playing,
      receivedAt: DateTime.now(),
    );
    _saveResume();
    _scheduleTrackEnd();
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
    _resume.putIfAbsent(s.itemId!, _Resume.new)
      ..track = s.trackIndex
      ..position = s.positionAt(DateTime.now());
  }

  void _scheduleTrackEnd() {
    _trackEnd?.cancel();
    final s = _state.value;
    if (!s.playing) return;
    _trackEnd = Timer(s.duration - s.position, () => _skip(1));
  }

  @override
  void dispose() {
    _trackEnd?.cancel();
    _state.dispose();
    screenOn.dispose();
    status.dispose();
  }
}
