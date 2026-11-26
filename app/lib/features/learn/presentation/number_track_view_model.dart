import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/learn_providers.dart';
import '../domain/number_track.dart';
import '../domain/speaker.dart';

abstract interface class NumberTrackActions {
  /// A: roll the die.
  void confirm();

  /// Right: one square forward.
  void forward();

  /// Y: says again what to do now.
  void hearAgain();
}

/// A new game each time the screen opens.
final numberTrackViewModelProvider =
    NotifierProvider.autoDispose<NumberTrackViewModel, NumberTrack>(
      NumberTrackViewModel.new,
    );

class NumberTrackViewModel extends Notifier<NumberTrack>
    implements NumberTrackActions {
  late Speaker _speaker;

  @override
  NumberTrack build() {
    _speaker = ref.watch(speakerProvider);
    ref.onDispose(_speaker.stop);
    Future.microtask(() => _speaker.say(['track_intro']));
    return const NumberTrack();
  }

  @override
  void confirm() {
    switch (state.phase) {
      case TrackPhase.roll:
        _roll();
      case TrackPhase.move:
        hearAgain();
      case TrackPhase.rolling || TrackPhase.done:
        break;
    }
  }

  /// The die tumbles for a moment, then its number is said.
  Future<void> _roll() async {
    state = state.roll(ref.read(learnRandomProvider).nextInt(2) + 1);
    unawaited(_speaker.say(['fx_roll']));
    await Future<void>.delayed(ref.read(learnRollProvider));
    if (!ref.mounted || state.phase != TrackPhase.rolling) return;
    state = state.landed();
    unawaited(_speaker.say(['roll_${state.rolled}']));
  }

  @override
  void forward() {
    if (state.phase != TrackPhase.move) {
      hearAgain();
      return;
    }
    final last = state.position + 1 == NumberTrack.last;
    final over = last && ref.read(learnVisitProvider.notifier).roundDone();
    state = state.step(visitOver: over);
    // Each square is named as the marker lands on it.
    _speaker.say([
      'n${state.position}',
      if (last) ...['fx_done', 'track_won', if (over) 'session_done'],
    ]);
  }

  @override
  void hearAgain() {
    switch (state.phase) {
      case TrackPhase.roll:
        _speaker.say(['roll_prompt']);
      case TrackPhase.move:
        _speaker.say(['move_${state.stepsLeft}']);
      case TrackPhase.rolling || TrackPhase.done:
        break;
    }
  }
}
