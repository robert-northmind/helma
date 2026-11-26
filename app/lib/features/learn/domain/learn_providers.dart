import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/l10n/language.dart';
import 'progress.dart';

/// The language the games speak and teach: the player's own until Y on
/// the Learn screen picks another, so a child can try some English on a
/// German player. Kept until the app restarts or the player's language
/// changes.
final learnLanguageProvider = NotifierProvider<LearnLanguage, Language>(
  LearnLanguage.new,
);

class LearnLanguage extends Notifier<Language> {
  @override
  Language build() => ref.watch(currentLanguageProvider);

  /// The next language, around again after the last.
  void next() =>
      state = Language.values[(state.index + 1) % Language.values.length];
}

/// Chance in the games (which numbers, which side); tests fix it.
final learnRandomProvider = Provider<Random>((_) => Random());

/// The breath between two things said or shown; tests set it to zero.
final learnPaceProvider = Provider<Duration>(
  (_) => const Duration(milliseconds: 450),
);

/// How long the die tumbles; tests set it to zero.
final learnRollProvider = Provider<Duration>(
  (_) => const Duration(milliseconds: 800),
);

/// Today, in days since 1970 (local time).
final learnTodayProvider = Provider<int Function()>(
  (_) => () {
    final now = DateTime.now();
    return DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
  },
);

/// What the child has practised. Read from the device service when first
/// used (the Learn screen opens before any game) and saved after every
/// answer.
final learnProgressProvider =
    NotifierProvider<LearnProgressNotifier, LearnProgress>(
      LearnProgressNotifier.new,
    );

class LearnProgressNotifier extends Notifier<LearnProgress> {
  @override
  LearnProgress build() {
    final backend = ref.watch(playerBackendProvider);
    unawaited(
      backend
          .learnProgress()
          .then((json) {
            // Answers given before it arrived stay.
            final stored = LearnProgress.fromJson(json);
            state = LearnProgress({...stored.items, ...state.items});
          })
          .catchError((Object e) => debugPrint('learn progress: $e')),
    );
    return const LearnProgress();
  }

  /// The first answer to [item] in a task was [right].
  void record(String item, {required bool right}) {
    state = state.record(
      item,
      right: right,
      day: ref.read(learnTodayProvider)(),
    );
    unawaited(
      ref
          .read(playerBackendProvider)
          .setLearnProgress(state.toJson())
          .catchError((Object e) => debugPrint('learn progress: $e')),
    );
  }

  /// Forgets everything (Parent mode).
  void reset() {
    state = const LearnProgress();
    unawaited(
      ref
          .read(playerBackendProvider)
          .setLearnProgress(state.toJson())
          .catchError((Object e) => debugPrint('learn progress: $e')),
    );
  }
}

/// Rounds played since Learn was opened. After [roundsPerVisit] the games
/// say goodbye and go home: a visit ends on its own.
final learnVisitProvider = NotifierProvider<LearnVisit, int>(LearnVisit.new);

const roundsPerVisit = 3;

class LearnVisit extends Notifier<int> {
  @override
  int build() => 0;

  void start() => state = 0;

  /// One more round done; true when that was the visit's last.
  bool roundDone() {
    state++;
    return state >= roundsPerVisit;
  }
}
