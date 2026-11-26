import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/games.dart';
import '../domain/learn_providers.dart';
import '../domain/speaker.dart';
import '../domain/task.dart';

enum SetPhase { ask, explain, right, done }

class ClockSetState {
  const ClockSetState({
    required this.item,
    required this.target,
    required this.minutes,
    required this.index,
    required this.total,
    this.phase = SetPhase.ask,
    this.tries = 0,
    this.visitOver = false,
  });

  final String item;

  /// The time asked for.
  final ShowClock target;

  /// Where the hands are, in minutes. It runs on past twelve in either
  /// direction, so the hands always turn the short way.
  final int minutes;
  final int index, total;
  final SetPhase phase;
  final int tries;
  final bool visitOver;

  /// How far one press turns the hands: an hour, or half of one when half
  /// hours are asked.
  int get step => target.half ? 30 : 60;

  /// The time the hands show now.
  ShowClock get shown {
    final m = minutes % 720;
    final half = m % 60 != 0;
    final hour = ((m + (half ? 30 : 0)) ~/ 60) % 12;
    return ShowClock(hour == 0 ? 12 : hour, half: half);
  }

  ClockSetState copyWith({
    int? minutes,
    SetPhase? phase,
    int? tries,
    bool? visitOver,
  }) => ClockSetState(
    item: item,
    target: target,
    minutes: minutes ?? this.minutes,
    index: index,
    total: total,
    phase: phase ?? this.phase,
    tries: tries ?? this.tries,
    visitOver: visitOver ?? this.visitOver,
  );
}

abstract interface class ClockSetActions {
  /// Left or right: the hands one step back or on.
  void turn(int delta);

  /// A: this is the time.
  void confirm();

  /// Y: the time asked for, once more.
  void hearAgain();
}

/// One round of setting the clock.
final clockSetViewModelProvider =
    NotifierProvider.autoDispose<ClockSetViewModel, ClockSetState>(
      ClockSetViewModel.new,
    );

class ClockSetViewModel extends Notifier<ClockSetState>
    implements ClockSetActions {
  late Speaker _speaker;
  late List<String> _items;
  int _run = 0;

  @override
  ClockSetState build() {
    _speaker = ref.watch(speakerProvider);
    ref.onDispose(() {
      _run++;
      _speaker.stop();
    });
    final random = ref.read(learnRandomProvider);
    _items = ref
        .read(learnProgressProvider)
        .pick(
          ladderOf(LearnGame.set, ref.read(learnLanguageProvider).code),
          day: ref.read(learnTodayProvider)(),
          shuffle: (list) => list.shuffle(random),
          count: 5,
        );
    final first = _question(0);
    Future.microtask(() => _say([..._ask(first), 'set_how'], ++_run));
    return first;
  }

  ClockSetState _question(int index) {
    final [kind, hour] = _items[index].split(':');
    final target = ShowClock(int.parse(hour), half: kind == 'sethalf');
    return ClockSetState(
      item: _items[index],
      target: target,
      minutes: _elsewhere(target),
      index: index,
      total: _items.length,
    );
  }

  /// A time other than [target] to start from, on the same kind of step.
  int _elsewhere(ShowClock target) {
    final step = target.half ? 30 : 60;
    final away = 1 + ref.read(learnRandomProvider).nextInt(720 ~/ step - 1);
    return (target.minutes + away * step) % 720;
  }

  List<String> _ask(ClockSetState s) => [
    s.target.half ? 'sethalf_q_${s.target.hour}' : 'set_q_${s.target.hour}',
  ];

  Future<void> _say(List<String> clips, int run) async {
    if (run != _run) return;
    await _speaker.say(clips);
  }

  Future<void> _pause(int run) async {
    if (run != _run) return;
    await Future<void>.delayed(ref.read(learnPaceProvider));
  }

  @override
  void turn(int delta) {
    if (state.phase != SetPhase.ask) return;
    state = state.copyWith(minutes: state.minutes + delta * state.step);
  }

  @override
  void confirm() {
    if (state.phase != SetPhase.ask) return;
    final right = state.minutes % 720 == state.target.minutes;
    if (state.tries == 0) {
      ref.read(learnProgressProvider.notifier).record(state.item, right: right);
    }
    right ? _right() : _wrong();
  }

  Future<void> _right() async {
    final run = ++_run;
    state = state.copyWith(phase: SetPhase.right);
    await _say(['fx_right', clockIsClip(state.target)], run);
    await _pause(run);
    if (run != _run) return;
    final next = state.index + 1;
    if (next < state.total) {
      state = _question(next);
      await _say(_ask(state), run);
      return;
    }
    final over = ref.read(learnVisitProvider.notifier).roundDone();
    state = state.copyWith(phase: SetPhase.done, visitOver: over);
    await _say(['fx_done', over ? 'session_done' : 'round_done'], run);
  }

  /// Says what the clock shows, turns it to the time asked for and says
  /// why that is right, then starts it somewhere else for another go.
  Future<void> _wrong() async {
    final run = ++_run;
    state = state.copyWith(phase: SetPhase.explain, tries: state.tries + 1);
    await _say(['fx_wrong', clockIsClip(state.shown)], run);
    await _pause(run);
    if (run != _run) return;
    // The short way round.
    var turn = (state.target.minutes - state.minutes) % 720;
    if (turn > 360) turn -= 720;
    state = state.copyWith(minutes: state.minutes + turn);
    await _say([clockWhyClip(state.target)], run);
    await _pause(run);
    if (run != _run) return;
    state = state.copyWith(
      phase: SetPhase.ask,
      minutes: _elsewhere(state.target),
    );
    await _say(['again', ..._ask(state)], run);
  }

  @override
  void hearAgain() {
    if (state.phase == SetPhase.ask) _say(_ask(state), ++_run);
  }
}
