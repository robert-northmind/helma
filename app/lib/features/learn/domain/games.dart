import 'dart:math';

import 'progress.dart';
import 'task.dart';
import 'words.dart';

/// The games on the Learn screen, in its order: numbers, clock, letters.
enum LearnGame {
  /// How many are there?
  count('g_count'),

  /// The number track: step along 1–10.
  track('g_track'),

  /// What comes after?
  next('g_next'),

  /// Where are more?
  more('g_more'),

  /// Which clock shows the time?
  clock('g_clock'),

  /// Set the clock to the time.
  set('g_set'),

  /// Which letter makes this sound?
  letters('g_letters'),

  /// Which picture starts with this letter?
  first('g_first');

  const LearnGame(this.nameClip);

  /// The game's name, said when it is selected.
  final String nameClip;

  /// Its screen's last path segment.
  String get path => name;
}

/// The hours in the order they are taught: the corners of the face first.
const _hours = [3, 6, 9, 12, 1, 2, 4, 5, 7, 8, 10, 11];

/// Pairs to compare, far apart first.
const _pairs = [
  (1, 3), (2, 5), (1, 4), (3, 6), (2, 4), (4, 7), (3, 5), (5, 8), //
  (4, 6), (6, 9), (2, 3), (4, 5), (6, 7), (7, 8), (8, 9), (9, 10),
];

/// A clip's name as its file has it: a-z, 0-9 and _ only (the service
/// plays nothing else), so letters are small and å, ä, ö written out. The
/// same as `clip_name` in `scripts/make_learn_speech.py`.
String clipName(String name) => name
    .toLowerCase()
    .replaceAll('å', 'aa')
    .replaceAll('ä', 'ae')
    .replaceAll('ö', 'oe');

/// The item for [letter] in the [kind] game ("letter" or "first"). Each
/// language has its own letters and sounds, so what a child knows of one
/// says nothing about another: "letter:M" is German (as it was before the
/// games spoke anything else), "letter:M.sv" Swedish. Numbers and the
/// clock are the same in every language and have one item each.
String letterItem(String kind, String letter, String language) =>
    language == 'de' ? '$kind:$letter' : '$kind:$letter.$language';

/// [game]'s items in [language] from first to last taught; a child moves
/// along it as items become known.
List<String> ladderOf(LearnGame game, String language) => switch (game) {
  LearnGame.count => [for (var n = 1; n <= 10; n++) 'count:$n'],
  LearnGame.track => const [],
  LearnGame.next => [for (var n = 1; n <= 9; n++) 'next:$n'],
  LearnGame.more => [for (final (a, b) in _pairs) 'more:$a-$b'],
  LearnGame.clock => [
    for (final kind in ['hand', 'hour', 'half'])
      for (final h in _hours) '$kind:$h',
  ],
  LearnGame.set => [
    for (final kind in ['set', 'sethalf'])
      for (final h in _hours) '$kind:$h',
  ],
  LearnGame.letters => [
    for (final l in learnWords[language]!.letterOrder)
      letterItem('letter', l, language),
  ],
  LearnGame.first => [
    for (final l in learnWords[language]!.letterOrder)
      letterItem('first', l, language),
  ],
};

/// "is_3", or "is_half_3" for half past two.
String clockIsClip(ShowClock c) =>
    c.half ? 'is_half_${c.hour}' : 'is_${c.hour}';

/// Why it is that time: where the hands point.
String clockWhyClip(ShowClock c) =>
    c.half ? 'half_x_${c.hour}' : 'hour_x_${c.hour}';

/// Builds the question for [item] of one of the choosing games.
/// [progress] decides which letters may stand next to the right one.
/// [avoid]: pictures the round has shown, so the next ones differ; the
/// ones used here are added.
Task buildTask(
  String item,
  LearnProgress progress,
  Random random, {
  Set<String>? avoid,
}) {
  final [kind, what] = item.split(':');
  // A letter's item names its language, unless that is German.
  final [letter, ...rest] = what.split('.');
  final language = rest.firstOrNull ?? 'de';
  final words = learnWords[language]!;
  switch (kind) {
    case 'count':
      final n = int.parse(what);
      final options = _near(n, 1, 10, random);
      final answer = options.indexOf(n);
      // Mostly things, now and then plain dots.
      final pick = random.nextInt(countables.length + 2);
      final picture = pick < countables.length ? countables[pick] : null;
      return Task(
        item: item,
        ask: const ['count_q'],
        stage: ShowDots(n, picture: picture),
        options: [for (final o in options) ShowNumeral(o)],
        answer: answer,
        explain: (_) => [
          for (var i = 1; i <= n; i++) Step(['n$i'], mark: i),
          Step(['count_a_$n'], mark: n, option: answer),
        ],
        praise: ['fx_right', 'count_a_$n'],
      );
    case 'next':
      final n = int.parse(what);
      final from = max(1, n - 2);
      final options = _near(n + 1, 1, 10, random, not: n);
      final answer = options.indexOf(n + 1);
      return Task(
        item: item,
        ask: ['next_q_$n'],
        stage: ShowRow(from, n),
        options: [for (final o in options) ShowNumeral(o)],
        answer: answer,
        explain: (_) => [
          for (var i = from; i <= n; i++) Step(['n$i'], mark: i - from + 1),
          Step(['next_a_$n'], mark: n - from + 2, option: answer),
        ],
        praise: ['fx_right', 'next_a_$n'],
      );
    case 'more':
      final [a, b] = what.split('-').map(int.parse).toList();
      final bigLeft = random.nextBool();
      final (left, right) = bigLeft ? (b, a) : (a, b);
      final answer = bigLeft ? 0 : 1;
      return Task(
        item: item,
        ask: const ['more_q'],
        options: [ShowDots(left), ShowDots(right)],
        answer: answer,
        explain: (_) => [
          Step(['here_$left'], option: 0),
          Step(['andhere_$right'], option: 1),
          Step(['more_a_$b'], option: answer),
        ],
        praise: ['fx_right', 'more_a_$b'],
      );
    case 'hand' || 'hour' || 'half':
      final hour = int.parse(what);
      final half = kind == 'half';
      ShowClock clock(int h) =>
          ShowClock(h, half: half, minuteHand: kind != 'hand');
      final others = [
        for (var h = 1; h <= 12; h++)
          if (h != hour) h,
      ]..shuffle(random);
      // "Halb drei" taken for half past three is the usual slip, so that
      // clock is always among the choices.
      final wrong = half
          ? [hour % 12 + 1, others.firstWhere((h) => h != hour % 12 + 1)]
          : others.take(2).toList();
      final options = [clock(hour), for (final h in wrong) clock(h)]
        ..shuffle(random);
      final answer = options.indexWhere((c) => c.hour == hour);
      return Task(
        item: item,
        ask: [half ? 'half_q_$hour' : 'clock_q_$hour'],
        options: options,
        answer: answer,
        explain: (chosen) => [
          Step([clockIsClip(options[chosen])], option: chosen),
          Step([clockWhyClip(options[answer])], option: answer),
        ],
        praise: ['fx_right', clockIsClip(options[answer])],
      );
    case 'letter':
      final options = _letters(letter, progress, 'letter', language, random);
      final answer = options.indexOf(letter);
      return Task(
        item: item,
        ask: [clipName('askl_$letter')],
        stage: ShowPicture(words.wordsByLetter[letter]!.first),
        options: [for (final l in options) ShowLetter(l)],
        answer: answer,
        explain: (chosen) => [
          Step([clipName('isl_${options[chosen]}')], option: chosen),
          Step([clipName('isl_$letter')], option: answer),
        ],
        praise: ['fx_right', clipName('snd_$letter')],
        teach: [
          Step([clipName('teach_$letter')]),
        ],
        teachShow: ShowLetter(letter),
      );
    case 'first':
      final letters = _letters(letter, progress, 'first', language, random);
      final shown = [
        for (final l in letters) _word(words.wordsByLetter[l]!, avoid, random),
      ];
      final answer = letters.indexOf(letter);
      return Task(
        item: item,
        ask: [clipName('startq_$letter')],
        stage: ShowLetter(letter),
        options: [for (final w in shown) ShowPicture(w)],
        answer: answer,
        explain: (chosen) => [
          Step(['starts_${shown[chosen]}'], option: chosen),
          Step(['starts_${shown[answer]}'], option: answer),
        ],
        praise: ['fx_right', 'starts_${shown[answer]}'],
        focus: [
          for (final w in shown) ['w_$w'],
        ],
      );
  }
  throw ArgumentError.value(item, 'item');
}

/// [n] and two numbers close to it within [low]–[high] (never [not]), in
/// counting order.
List<int> _near(int n, int low, int high, Random random, {int? not}) {
  final close = [
    for (final d in [-2, -1, 1, 2])
      if (n + d >= low && n + d <= high && n + d != not) n + d,
  ]..shuffle(random);
  return [n, ...close.take(2)]..sort();
}

/// One of [words] (a letter's), if possible one not in [avoid] (the
/// pictures a round has shown already); it is added to [avoid].
String _word(List<String> words, Set<String>? avoid, Random random) {
  final fresh = [
    for (final w in words)
      if (!(avoid?.contains(w) ?? false)) w,
  ];
  final from = fresh.isEmpty ? words : fresh;
  final word = from[random.nextInt(from.length)];
  avoid?.add(word);
  return word;
}

/// [letter] and two others of [language], mixed: ones already met in the
/// [kind] game, else the first of the alphabet's teaching order. Never one
/// that makes [letter]'s sound (an English C next to K).
List<String> _letters(
  String letter,
  LearnProgress progress,
  String kind,
  String language,
  Random random,
) {
  final words = learnWords[language]!;
  final same = {
    for (final group in words.alike)
      if (group.contains(letter)) ...group,
  };
  final others = [
    for (final l in words.letterOrder)
      if (l != letter && !same.contains(l)) l,
  ];
  final met = [
    for (final l in others)
      if (progress.seen(letterItem(kind, l, language))) l,
  ];
  final early = [
    for (final l in others.take(4))
      if (!met.contains(l)) l,
  ];
  met.shuffle(random);
  return [
    letter,
    ...[...met, ...early].take(2),
  ]..shuffle(random);
}

/// Every clip the games may ask for in [language], so a test can check
/// each one exists.
Set<String> allClips(String language) {
  final progress = const LearnProgress();
  final random = Random(1);
  final clips = <String>{
    'menu', 'how_pick', 'again', 'round_done', 'session_done', //
    'fx_start', 'fx_right', 'fx_wrong', 'fx_done',
    'fx_roll', 'track_intro', 'roll_prompt', 'roll_1', 'roll_2', //
    'move_1', 'move_2', 'track_won', 'set_how',
    for (var n = 1; n <= 12; n++) ...[
      'n$n', 'is_$n', 'is_half_$n', 'hour_x_$n', 'half_x_$n', //
      'set_q_$n', 'sethalf_q_$n',
    ],
    for (final g in LearnGame.values) g.nameClip,
  };
  for (final game in LearnGame.values) {
    if (game == LearnGame.track || game == LearnGame.set) continue;
    for (final item in ladderOf(game, language)) {
      // Several times: pictures and neighbours vary.
      for (var i = 0; i < 12; i++) {
        final t = buildTask(item, progress, random);
        clips
          ..addAll(t.ask)
          ..addAll(t.praise)
          ..addAll([...?t.teach].expand((s) => s.clips))
          ..addAll([...?t.focus].expand((c) => c));
        for (var o = 0; o < t.options.length; o++) {
          clips.addAll(t.explain(o).expand((s) => s.clips));
        }
      }
    }
  }
  return clips;
}
