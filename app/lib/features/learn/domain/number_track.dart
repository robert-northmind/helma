/// What the number track waits for.
enum TrackPhase {
  /// A rolls the die.
  roll,

  /// The die tumbles.
  rolling,

  /// Right steps, once for each step the wheel gave.
  move,

  /// Reached the last square: the round is over.
  done,
}

/// The number track: a straight row of squares 1–10. The die shows 1 or
/// 2, and the marker steps that many squares, each one named aloud. After
/// the board game in Siegler & Ramani (2008), which taught preschoolers
/// how numbers line up in about an hour of play.
class NumberTrack {
  const NumberTrack({
    this.position = 0,
    this.phase = TrackPhase.roll,
    this.rolled = 0,
    this.stepsLeft = 0,
    this.visitOver = false,
  });

  /// The last square.
  static const last = 10;

  /// The marker's square; 0 is the start, before square 1.
  final int position;
  final TrackPhase phase;

  /// What the die shows (1 or 2); 0 before the first roll.
  final int rolled;

  /// Steps still to take this turn.
  final int stepsLeft;

  /// With [TrackPhase.done]: that was the visit's last round.
  final bool visitOver;

  /// The die is thrown and will show [value] (1 or 2). One square before
  /// the end it only shows 1, so the marker never overshoots.
  NumberTrack roll(int value) {
    if (phase != TrackPhase.roll) return this;
    return NumberTrack(
      position: position,
      phase: TrackPhase.rolling,
      rolled: value.clamp(1, 2).clamp(1, last - position),
    );
  }

  /// The die has come to rest: its steps can be taken.
  NumberTrack landed() => phase != TrackPhase.rolling
      ? this
      : NumberTrack(
          position: position,
          phase: TrackPhase.move,
          rolled: rolled,
          stepsLeft: rolled,
        );

  /// One square forward.
  NumberTrack step({bool visitOver = false}) {
    if (phase != TrackPhase.move) return this;
    final at = position + 1;
    final left = stepsLeft - 1;
    return NumberTrack(
      position: at,
      phase: at == last
          ? TrackPhase.done
          : (left == 0 ? TrackPhase.roll : TrackPhase.move),
      rolled: rolled,
      stepsLeft: left,
      visitOver: at == last && visitOver,
    );
  }
}
