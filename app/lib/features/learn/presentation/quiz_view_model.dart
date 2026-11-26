import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/games.dart';
import '../domain/learn_providers.dart';
import '../domain/speaker.dart';
import '../domain/task.dart';

enum QuizPhase {
  /// A new item is shown and named before it is asked.
  teach,

  /// Waiting for a choice.
  ask,

  /// A wrong choice: what it was and what is right, shown and said.
  explain,

  /// The right choice; the next question follows.
  right,

  /// The round is over.
  done,
}

class QuizState {
  const QuizState({
    required this.task,
    required this.index,
    required this.total,
    this.phase = QuizPhase.ask,
    this.selected = -1,
    this.tries = 0,
    this.mark,
    this.lit,
    this.gone = const {},
    this.visitOver = false,
  });

  final Task task;

  /// Which question of the round, from 0, of [total].
  final int index, total;
  final QuizPhase phase;

  /// The choice the cursor is on; -1 while it is on none (each question
  /// starts so: no card is favoured, and a picture is named when the
  /// cursor first reaches it).
  final int selected;

  /// Wrong choices so far in this question.
  final int tries;

  /// While explaining: how much of the stage is lit, and which choice.
  final int? mark, lit;

  /// Wrong choices already tried: they are taken away.
  final Set<int> gone;

  /// With [QuizPhase.done]: that was the visit's last round.
  final bool visitOver;

  QuizState copyWith({
    QuizPhase? phase,
    int? selected,
    int? tries,
    int? Function()? mark,
    int? Function()? lit,
    Set<int>? gone,
    bool? visitOver,
  }) => QuizState(
    task: task,
    index: index,
    total: total,
    phase: phase ?? this.phase,
    selected: selected ?? this.selected,
    tries: tries ?? this.tries,
    mark: mark == null ? this.mark : mark(),
    lit: lit == null ? this.lit : lit(),
    gone: gone ?? this.gone,
    visitOver: visitOver ?? this.visitOver,
  );
}

abstract interface class QuizActions {
  /// Left or right: the cursor to the next choice.
  void move(int delta);

  /// A: take the choice under the cursor.
  void confirm();

  /// Y: the question once more.
  void hearAgain();
}

/// One round of a choosing game: a new one each time its screen opens.
final quizViewModelProvider = NotifierProvider.autoDispose
    .family<QuizViewModel, QuizState, LearnGame>(QuizViewModel.new);

class QuizViewModel extends Notifier<QuizState> implements QuizActions {
  QuizViewModel(this.game);
  final LearnGame game;

  late Speaker _speaker;
  late List<String> _items;

  /// Pictures this round has shown.
  final _shown = <String>{};

  /// Counts what is being shown and said, so a sequence that was replaced
  /// (or whose screen closed) stops.
  int _run = 0;

  @override
  QuizState build() {
    _speaker = ref.watch(speakerProvider);
    ref.onDispose(() {
      _run++;
      _speaker.stop();
    });
    final random = ref.read(learnRandomProvider);
    _shown.clear();
    _items = ref
        .read(learnProgressProvider)
        .pick(
          ladderOf(game, ref.read(learnLanguageProvider).code),
          day: ref.read(learnTodayProvider)(),
          shuffle: (list) => list.shuffle(random),
        );
    final first = _question(0);
    Future.microtask(() => _present(first, first: true));
    return first;
  }

  QuizState _question(int index) {
    final progress = ref.read(learnProgressProvider);
    final task = buildTask(
      _items[index],
      progress,
      ref.read(learnRandomProvider),
      avoid: _shown,
    );
    return QuizState(
      task: task,
      index: index,
      total: _items.length,
      // Something never met is shown and named first.
      phase: task.teach != null && !progress.seen(task.item)
          ? QuizPhase.teach
          : QuizPhase.ask,
    );
  }

  /// Teaches the item if it is new, then asks.
  Future<void> _present(QuizState question, {bool first = false}) async {
    final run = ++_run;
    state = question;
    if (question.phase == QuizPhase.teach) {
      await _steps(question.task.teach!, run);
      if (run != _run) return;
      state = state.copyWith(phase: QuizPhase.ask, mark: () => null);
    }
    await _say([...question.task.ask, if (first) 'how_pick'], run);
  }

  Future<void> _say(List<String> clips, int run) async {
    if (run != _run) return;
    await _speaker.say(clips);
  }

  Future<void> _pause(int run) async {
    if (run != _run) return;
    await Future<void>.delayed(ref.read(learnPaceProvider));
  }

  Future<void> _steps(List<Step> steps, int run) async {
    for (final step in steps) {
      if (run != _run) return;
      state = state.copyWith(mark: () => step.mark, lit: () => step.option);
      await _say(step.clips, run);
      await _pause(run);
    }
  }

  @override
  void move(int delta) {
    if (state.phase != QuizPhase.ask) return;
    final n = state.task.options.length;
    // The first press, either way, goes to the first card.
    var to = state.selected < 0 ? -1 : state.selected;
    final by = state.selected < 0 ? 1 : delta;
    do {
      to += by;
    } while (to >= 0 && to < n && state.gone.contains(to));
    if (to < 0 || to >= n) return;
    state = state.copyWith(selected: to);
    final word = state.task.focus?[to];
    if (word != null) _say(word, ++_run);
  }

  @override
  void confirm() {
    if (state.phase != QuizPhase.ask) return;
    final task = state.task;
    // Nothing chosen yet: how to choose, and the question.
    if (state.selected < 0) {
      _say(['how_pick', ...task.ask], ++_run);
      return;
    }
    final right = state.selected == task.answer;
    // Only the first answer counts for what is known.
    if (state.tries == 0) {
      ref.read(learnProgressProvider.notifier).record(task.item, right: right);
    }
    right ? _right() : _wrong(state.selected);
  }

  Future<void> _right() async {
    final run = ++_run;
    state = state.copyWith(phase: QuizPhase.right, lit: () => state.selected);
    await _say(state.task.praise, run);
    await _pause(run);
    if (run != _run) return;
    final next = state.index + 1;
    if (next < state.total) {
      await _present(_question(next));
      return;
    }
    final over = ref.read(learnVisitProvider.notifier).roundDone();
    state = state.copyWith(
      phase: QuizPhase.done,
      visitOver: over,
      lit: () => null,
    );
    await _say(['fx_done', over ? 'session_done' : 'round_done'], run);
  }

  Future<void> _wrong(int chosen) async {
    final run = ++_run;
    state = state.copyWith(phase: QuizPhase.explain, tries: state.tries + 1);
    await _say(const ['fx_wrong'], run);
    await _steps(state.task.explain(chosen), run);
    if (run != _run) return;
    // The wrong one goes, and the cursor is on none again.
    state = state.copyWith(
      phase: QuizPhase.ask,
      gone: {...state.gone, chosen},
      selected: -1,
      mark: () => null,
      lit: () => null,
    );
    await _say(['again', ...state.task.ask], run);
  }

  @override
  void hearAgain() {
    if (state.phase == QuizPhase.ask) _say(state.task.ask, ++_run);
  }
}
