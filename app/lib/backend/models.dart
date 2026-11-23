import 'package:flutter/foundation.dart';

enum ItemKind { album, audiobook }

/// Semantic button actions. Screens handle these, never raw keys. They come
/// from the keyboard on the Mac and from the device service on the Pi.
enum PadAction { up, down, left, right, a, b, x, y, select, home, start }

/// A press or release of one button.
typedef PadEvent = ({PadAction action, bool pressed});

/// One cover in the library: an album or an audiobook.
@immutable
class LibraryItem {
  const LibraryItem({
    required this.id,
    required this.title,
    required this.kind,
    required this.trackCount,
    this.coverUrl,
    this.color = 0xff4a6fa5,
  });

  final String id;
  final String title;
  final ItemKind kind;
  final int trackCount;

  /// Pre-sized cover image served by the device service. Null shows a
  /// generated placeholder in [color].
  final String? coverUrl;
  final int color;
}

/// Snapshot of playback, sent by the backend only when something changes.
///
/// The position is not streamed: the UI extrapolates it from [position] and
/// [receivedAt] while [playing].
@immutable
class PlayerState {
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

  Duration positionAt(DateTime now) {
    if (!playing) return position;
    final p = position + now.difference(receivedAt);
    return p > duration ? duration : p;
  }
}
