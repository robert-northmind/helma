import 'dart:convert';

/// How well one item ("count:5", "letter:M") is known.
class ItemState {
  const ItemState(this.box, this.day);

  /// 0: missed last time. 1: right once. 2 and 3: known, asked again
  /// after a day, then after three.
  final int box;

  /// When it was last asked, in days since 1970.
  final int day;
}

/// What the child has practised, item by item. Unchanging: [record] gives
/// a new one.
class LearnProgress {
  const LearnProgress([this.items = const {}]);

  /// From [toJson]; anything unreadable gives an empty one.
  factory LearnProgress.fromJson(String? json) {
    if (json == null) return const LearnProgress();
    try {
      final map = jsonDecode(json) as Map<String, Object?>;
      return LearnProgress({
        for (final e in map.entries)
          if (e.value case [final int box, final int day])
            e.key: ItemState(box.clamp(0, 3), day),
      });
    } on Object {
      return const LearnProgress();
    }
  }

  final Map<String, ItemState> items;

  String toJson() => jsonEncode({
    for (final e in items.entries) e.key: [e.value.box, e.value.day],
  });

  bool seen(String item) => items.containsKey(item);

  /// Right twice running, or right the very first time it was asked.
  bool known(String item) => (items[item]?.box ?? 0) >= 2;

  /// Asked before but not known yet.
  bool practising(String item) => seen(item) && !known(item);

  /// Time to ask a known item again.
  bool due(String item, int day) {
    final state = items[item];
    if (state == null) return false;
    final wait = switch (state.box) {
      2 => 1,
      3 => 3,
      _ => 0,
    };
    return day - state.day >= wait;
  }

  /// The first answer to [item] in a task was [right]. Right on the very
  /// first meeting counts as known already (a child who can count to five
  /// isn't walked through it); a miss starts the item over.
  LearnProgress record(String item, {required bool right, required int day}) {
    final before = items[item];
    final box = !right
        ? 0
        : before == null
        ? 2
        : (before.box + 1).clamp(0, 3);
    return LearnProgress({...items, item: ItemState(box, day)});
  }

  /// [ladder]'s items for one round of [count] tasks: the ones being
  /// practised (new ones join, in the ladder's order, while fewer than
  /// [practice] are), known ones that are due, then other known ones.
  /// [shuffle] mixes a list in place.
  List<String> pick(
    List<String> ladder, {
    required int day,
    required void Function(List<String>) shuffle,
    int count = 6,
    int practice = 3,
  }) {
    final learning = ladder.where(practising).toList();
    for (final item in ladder) {
      if (learning.length >= practice) break;
      if (!seen(item)) learning.add(item);
    }
    final known = ladder.where(this.known).toList();
    shuffle(known);
    final due = known.where((i) => this.due(i, day)).toList();
    final rest = known.where((i) => !due.contains(i)).toList();

    final round = <String>[
      ...learning,
      ...due.take(2),
      ...learning,
      ...due.skip(2),
      ...rest,
    ].take(count).toList();
    // Too few to fill a round: go through them again.
    for (var i = 0; round.length < count && round.isNotEmpty; i++) {
      round.add(round[i]);
    }
    shuffle(round);
    // Not the same item twice running, where another order allows.
    for (var i = 1; i < round.length; i++) {
      if (round[i] != round[i - 1]) continue;
      final swap = round.indexWhere(
        (other) => other != round[i] && other != round[i - 1],
        i + 1,
      );
      if (swap > 0) {
        final held = round[i];
        round[i] = round[swap];
        round[swap] = held;
      }
    }
    return round;
  }
}
