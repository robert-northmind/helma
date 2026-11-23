import 'package:equatable/equatable.dart';

enum ItemKind { album, audiobook }

/// One cover in the library: an album or an audiobook.
class LibraryItem extends Equatable {
  const LibraryItem({
    required this.id,
    required this.title,
    required this.kind,
    required this.trackCount,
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

  LibraryItem withResume(int track, String trackTitle, Duration position) =>
      LibraryItem(
        id: id,
        title: title,
        kind: kind,
        trackCount: trackCount,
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
    coverUrl,
    color,
    resumeTrack,
    resumeTrackTitle,
    resumePosition,
  ];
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
    receivedAt,
  ];

  Duration positionAt(DateTime now) {
    if (!playing) return position;
    final p = position + now.difference(receivedAt);
    return p > duration ? duration : p;
  }
}

enum WifiState { connected, searching, disconnected, off }

/// What the status bar shows, from the device service.
class DeviceStatus extends Equatable {
  const DeviceStatus({
    required this.wifi,
    this.bars = 0,
    required this.clockSet,
  });

  /// Before the service has reported anything.
  const DeviceStatus.unknown() : this(wifi: WifiState.off, clockSet: false);

  final WifiState wifi;

  /// Signal strength 1–4 while connected, else 0.
  final int bars;

  /// The clock is right: synced this boot (the Pi has no clock battery).
  final bool clockSet;

  @override
  List<Object?> get props => [wifi, bars, clockSet];
}
