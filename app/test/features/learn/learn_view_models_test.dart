import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/features/learn/domain/games.dart';
import 'package:gpi_player/features/learn/domain/learn_providers.dart';
import 'package:gpi_player/features/learn/domain/number_track.dart';
import 'package:gpi_player/features/learn/presentation/clock_set_view_model.dart';
import 'package:gpi_player/features/learn/presentation/number_track_view_model.dart';
import 'package:gpi_player/features/learn/presentation/quiz_view_model.dart';

/// Lets what was started (speech, pauses of no length) run to its end.
Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late FakeBackend backend;
  late ProviderContainer container;

  setUp(() {
    backend = FakeBackend(latency: Duration.zero);
    container = ProviderContainer(
      overrides: [
        playerBackendProvider.overrideWithValue(backend),
        learnRandomProvider.overrideWithValue(Random(4)),
        learnPaceProvider.overrideWithValue(Duration.zero),
        learnRollProvider.overrideWithValue(Duration.zero),
        learnTodayProvider.overrideWithValue(() => 100),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(backend.dispose);
  });

  group('a choosing game', () {
    final provider = quizViewModelProvider(LearnGame.count);
    QuizViewModel vm() => container.read(provider.notifier);
    QuizState state() => container.read(provider);
    void select(int option) {
      if (state().selected < 0) vm().move(1);
      while (state().selected < option) {
        vm().move(1);
      }
      while (state().selected > option) {
        vm().move(-1);
      }
    }

    setUp(() => container.listen(provider, (_, _) {}));

    test('asks, and says how to choose the first time', () async {
      await _settle();
      expect(state().phase, QuizPhase.ask);
      expect(backend.said.last, ['count_q', 'how_pick']);
      vm().hearAgain();
      expect(backend.said.last, ['count_q']);
      // No card is selected until the first press, which takes the first.
      expect(state().selected, -1);
      vm().confirm();
      expect(state().phase, QuizPhase.ask);
      expect(backend.said.last, ['how_pick', 'count_q']);
      vm().move(-1);
      expect(state().selected, 0);
    });

    test(
      'the right choice is remembered and the next question comes',
      () async {
        await _settle();
        final item = state().task.item;
        select(state().task.answer);
        vm().confirm();
        expect(state().phase, QuizPhase.right);
        await _settle();
        expect(state().index, 1);
        expect(container.read(learnProgressProvider).known(item), isTrue);
        expect(backend.learnJson, contains(item));
      },
    );

    test('a wrong choice is explained, taken away and asked again', () async {
      await _settle();
      final task = state().task;
      final wrong = task.answer == 0 ? 1 : 0;
      select(wrong);
      vm().confirm();
      expect(state().phase, QuizPhase.explain);
      await _settle();
      expect(state().phase, QuizPhase.ask);
      expect(state().index, 0, reason: 'the same question again');
      expect(state().gone, {wrong});
      expect(state().selected, -1);
      expect(backend.said, contains(equals(['fx_wrong'])));
      expect(backend.said.last, ['again', ...task.ask]);
      expect(container.read(learnProgressProvider).known(task.item), isFalse);
      // Right on the second go doesn't make it known.
      select(task.answer);
      vm().confirm();
      await _settle();
      expect(container.read(learnProgressProvider).known(task.item), isFalse);
    });

    test('a round ends, and the third ends the visit', () async {
      Future<void> playRound() async {
        container.invalidate(provider);
        await _settle();
        while (state().phase != QuizPhase.done) {
          select(state().task.answer);
          vm().confirm();
          await _settle();
        }
      }

      await playRound();
      expect(state().visitOver, isFalse);
      expect(backend.said.last, ['fx_done', 'round_done']);
      await playRound();
      await playRound();
      expect(state().visitOver, isTrue);
      expect(backend.said.last, ['fx_done', 'session_done']);
    });
  });

  test('a new letter is shown and named before it is asked', () async {
    final provider = quizViewModelProvider(LearnGame.letters);
    container.listen(provider, (_, _) {});
    expect(container.read(provider).phase, QuizPhase.teach);
    await _settle();
    final state = container.read(provider);
    expect(state.phase, QuizPhase.ask);
    // The fake player is English: "letter:M.en".
    expect(state.task.item, 'letter:M.en');
    expect(backend.said, contains(equals(['teach_m'])));
    expect(backend.saidIn, 'en');
  });

  group('setting the clock', () {
    ClockSetViewModel vm() =>
        container.read(clockSetViewModelProvider.notifier);
    ClockSetState state() => container.read(clockSetViewModelProvider);

    setUp(() => container.listen(clockSetViewModelProvider, (_, _) {}));

    test('turning to the time and A is right', () async {
      await _settle();
      expect(backend.said.last, ['set_q_${state().target.hour}', 'set_how']);
      expect(state().minutes % 720, isNot(state().target.minutes));
      final item = state().item;
      while (state().minutes % 720 != state().target.minutes) {
        vm().turn(1);
      }
      vm().confirm();
      await _settle();
      expect(state().index, 1);
      expect(container.read(learnProgressProvider).known(item), isTrue);
    });

    test('a wrong time is named, shown right and asked again', () async {
      await _settle();
      final shown = state().shown;
      vm().confirm();
      await _settle();
      expect(backend.said, contains(equals(['fx_wrong', clockIsClip(shown)])));
      expect(backend.said, contains(equals([clockWhyClip(state().target)])));
      expect(state().phase, SetPhase.ask);
      expect(state().index, 0);
      expect(state().minutes % 720, isNot(state().target.minutes));
    });
  });

  group('the number track', () {
    NumberTrackViewModel vm() =>
        container.read(numberTrackViewModelProvider.notifier);
    NumberTrack game() => container.read(numberTrackViewModelProvider);

    setUp(() => container.listen(numberTrackViewModelProvider, (_, _) {}));

    test('names the roll and each square stepped onto', () async {
      await _settle();
      expect(backend.said.last, ['track_intro']);
      vm().forward();
      expect(game().position, 0, reason: 'not before rolling');
      expect(backend.said.last, ['roll_prompt']);
      vm().confirm();
      expect(game().phase, TrackPhase.rolling);
      expect(backend.said.last, ['fx_roll']);
      vm().forward();
      expect(game().position, 0, reason: 'not while the die tumbles');
      await _settle();
      expect(game().phase, TrackPhase.move);
      expect(backend.said.last, ['roll_${game().rolled}']);
      vm().forward();
      expect(backend.said.last, ['n1']);
    });

    test('ends at ten, never past it', () async {
      await _settle();
      while (game().phase != TrackPhase.done) {
        vm().confirm();
        await _settle();
        while (game().phase == TrackPhase.move) {
          vm().forward();
        }
      }
      expect(game().position, NumberTrack.last);
      expect(backend.said.last, ['n10', 'fx_done', 'track_won']);
      expect(container.read(learnVisitProvider), 1);
    });
  });
}
