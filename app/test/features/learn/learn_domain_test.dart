import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/features/learn/domain/games.dart';
import 'package:gpi_player/features/learn/domain/progress.dart';
import 'package:gpi_player/features/learn/domain/task.dart';
import 'package:gpi_player/features/learn/domain/words.dart';

void main() {
  group('LearnProgress', () {
    test('right at first sight is known; a miss starts over', () {
      var p = const LearnProgress().record('a', right: true, day: 1);
      expect(p.known('a'), isTrue);
      p = p.record('a', right: false, day: 1);
      expect(p.known('a'), isFalse);
      expect(p.practising('a'), isTrue);
      p = p.record('a', right: true, day: 1);
      expect(p.known('a'), isFalse, reason: 'right once after a miss');
      p = p.record('a', right: true, day: 1);
      expect(p.known('a'), isTrue);
    });

    test('known items come due after a day, then three', () {
      var p = const LearnProgress().record('a', right: true, day: 10);
      expect(p.due('a', 10), isFalse);
      expect(p.due('a', 11), isTrue);
      p = p.record('a', right: true, day: 11);
      expect(p.due('a', 13), isFalse);
      expect(p.due('a', 14), isTrue);
    });

    test('survives JSON, and rubbish gives an empty one', () {
      final p = const LearnProgress()
          .record('count:3', right: true, day: 5)
          .record('letter:M', right: false, day: 6);
      final back = LearnProgress.fromJson(p.toJson());
      expect(back.known('count:3'), isTrue);
      expect(back.practising('letter:M'), isTrue);
      expect(LearnProgress.fromJson('not json').items, isEmpty);
      expect(LearnProgress.fromJson(null).items, isEmpty);
    });

    test('a round starts with the first three of the ladder', () {
      final ladder = [for (var i = 1; i <= 10; i++) 'count:$i'];
      final round = const LearnProgress().pick(
        ladder,
        day: 1,
        shuffle: (l) => l.shuffle(Random(1)),
      );
      expect(round, hasLength(6));
      expect(round.toSet(), {'count:1', 'count:2', 'count:3'});
      for (var i = 1; i < round.length; i++) {
        expect(round[i], isNot(round[i - 1]), reason: '$round');
      }
    });

    test('new items join as others become known', () {
      final ladder = [for (var i = 1; i <= 10; i++) 'count:$i'];
      var p = const LearnProgress();
      for (final i in [1, 2, 3]) {
        p = p.record('count:$i', right: true, day: 1);
      }
      final round = p.pick(
        ladder,
        day: 2,
        shuffle: (l) => l.shuffle(Random(1)),
      );
      expect(round.toSet(), containsAll(['count:4', 'count:5', 'count:6']));
      expect(
        round.where((i) => ['count:1', 'count:2', 'count:3'].contains(i)),
        isNotEmpty,
        reason: 'known ones that are due come back',
      );
    });
  });

  group('games', () {
    for (final language in learnWords.keys) {
      final words = learnWords[language]!;

      test('$language: every question has its right answer among the '
          'choices', () {
        final random = Random(2);
        for (final game in LearnGame.values) {
          for (final item in ladderOf(game, language)) {
            if (game == LearnGame.set) continue;
            final task = buildTask(item, const LearnProgress(), random);
            final what = item.split(':').last.split('.').first;
            final right = task.options[task.answer];
            switch (right) {
              case ShowNumeral(:final n):
                expect(
                  n,
                  game == LearnGame.next
                      ? int.parse(what) + 1
                      : int.parse(what),
                  reason: item,
                );
              case ShowDots(:final n):
                expect(n, int.parse(what.split('-').last), reason: item);
              case ShowClock(:final hour, :final half):
                expect(hour, int.parse(what), reason: item);
                expect(half, item.startsWith('half'), reason: item);
              case ShowLetter(:final letter):
                expect(letter, what, reason: item);
              case ShowPicture(:final word):
                expect(words.wordsByLetter[what], contains(word), reason: item);
              case ShowRow():
                fail('a row is never a choice');
            }
            // No two choices alike.
            expect(
              task.options.map(_describe).toSet(),
              hasLength(task.options.length),
              reason: item,
            );
          }
        }
      });

      test('$language: every word has a picture, and one letter', () {
        final all = [...words.wordsByLetter.values.expand((w) => w)];
        for (final word in all) {
          expect(
            File('assets/learn/pictures/$word.png').existsSync(),
            isTrue,
            reason: word,
          );
        }
        // A picture's clips are named after it: it can't be two words.
        expect(all.toSet(), hasLength(all.length));
        expect(words.wordsByLetter.keys, unorderedEquals(words.letterOrder));
        expect(words.gameNames, hasLength(LearnGame.values.length));
      });

      test('$language: every clip the games ask for is recorded', () {
        final dir = Directory('assets/learn/$language');
        final recorded = {
          if (dir.existsSync())
            for (final f in dir.listSync())
              if (f.path.endsWith('.wav'))
                f.uri.pathSegments.last.split('.').first,
        };
        if (recorded.isEmpty) {
          markTestSkipped('no clips: run scripts/make_learn_speech.py');
          return;
        }
        final asked = allClips(language);
        expect(asked.difference(recorded), isEmpty);
        // The service plays no other names (`valid_clip`).
        for (final clip in asked) {
          expect(clip, matches(RegExp(r'^[a-z0-9_]+$')));
        }
      });

      test('$language: letters that sound alike are never side by side', () {
        final random = Random(3);
        for (final group in words.alike) {
          for (final kind in ['letter', 'first']) {
            // Having met them all, any could stand next to any.
            final met = LearnProgress({
              for (final l in words.letterOrder)
                letterItem(kind, l, language): const ItemState(2, 0),
            });
            for (final letter in group) {
              for (var i = 0; i < 40; i++) {
                final task = buildTask(
                  letterItem(kind, letter, language),
                  met,
                  random,
                );
                final shown = [
                  for (final o in task.options)
                    switch (o) {
                      ShowLetter(:final letter) => letter,
                      ShowPicture(:final word) =>
                        words.wordsByLetter.entries
                            .firstWhere((e) => e.value.contains(word))
                            .key,
                      _ => '',
                    },
                ];
                expect(shown.where(group.contains), [letter]);
              }
            }
          }
        }
      });
    }

    test('letters are learned in each language on their own; numbers and '
        'the clock once', () {
      final german = ladderOf(LearnGame.letters, 'de').toSet();
      final swedish = ladderOf(LearnGame.letters, 'sv').toSet();
      final english = ladderOf(LearnGame.letters, 'en').toSet();
      // German keeps the names it had before the other languages came.
      expect(german, contains('letter:M'));
      expect(german.intersection(swedish), isEmpty);
      expect(german.intersection(english), isEmpty);
      expect(swedish.intersection(english), isEmpty);
      for (final game in [LearnGame.count, LearnGame.clock, LearnGame.set]) {
        expect(ladderOf(game, 'sv'), ladderOf(game, 'de'));
        expect(ladderOf(game, 'en'), ladderOf(game, 'de'));
      }
    });

    test('a round shows a letter with different pictures', () {
      final shown = <String>{};
      final random = Random(1);
      final pictures = [
        for (var i = 0; i < 4; i++)
          buildTask('first:M', const LearnProgress(), random, avoid: shown)
              .options
              .whereType<ShowPicture>()
              .map((p) => p.word)
              .firstWhere(learnWords['de']!.wordsByLetter['M']!.contains),
      ];
      expect(pictures.toSet(), hasLength(4), reason: '$pictures');
    });

    test('half past is drawn half an hour before the hour it names', () {
      expect(const ShowClock(3, half: true).minutes, 150);
      expect(const ShowClock(1, half: true).minutes, 30);
      expect(const ShowClock(12).minutes, 0);
    });
  });
}

String _describe(Show s) => switch (s) {
  ShowNumeral(:final n) => 'n$n',
  ShowDots(:final n) => 'd$n',
  ShowClock(:final minutes) => 'c$minutes',
  ShowLetter(:final letter) => letter,
  ShowPicture(:final word) => word,
  ShowRow(:final from, :final to) => 'r$from-$to',
};
