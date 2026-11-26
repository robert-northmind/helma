/// Something a game shows: above the choices, or as one of them.
sealed class Show {
  const Show();
}

/// A number, written.
class ShowNumeral extends Show {
  const ShowNumeral(this.n);
  final int n;
}

/// [n] things in rows of five: [picture]s (a word's id), or dots.
class ShowDots extends Show {
  const ShowDots(this.n, {this.picture});
  final int n;
  final String? picture;
}

/// A clock at [hour] o'clock, or with [half] at half an hour before it
/// ("halb drei" is [hour] 3). Without [minuteHand], only the hour hand.
class ShowClock extends Show {
  const ShowClock(this.hour, {this.half = false, this.minuteHand = true});
  final int hour;
  final bool half, minuteHand;

  /// Minutes since twelve.
  int get minutes => (half ? hour * 60 - 30 : hour * 60) % 720;
}

/// A letter, as capital and small: "M m".
class ShowLetter extends Show {
  const ShowLetter(this.letter);
  final String letter;
}

/// A word's picture.
class ShowPicture extends Show {
  const ShowPicture(this.word);
  final String word;
}

/// The numbers [from] to [to] in a row, then an empty square for the next.
class ShowRow extends Show {
  const ShowRow(this.from, this.to);
  final int from, to;
}

/// One beat of an explanation: [clips] are said while [mark] parts of what
/// is shown are lit (things counted, squares of a row) and choice [option]
/// is pointed out.
class Step {
  const Step(this.clips, {this.mark, this.option});
  final List<String> clips;
  final int? mark;
  final int? option;
}

/// One question: something shown, a spoken prompt and two or three
/// choices.
class Task {
  const Task({
    required this.item,
    required this.ask,
    required this.options,
    required this.answer,
    required this.explain,
    required this.praise,
    this.stage,
    this.teach,
    this.teachShow,
    this.focus,
  });

  /// What this practises, for [LearnProgress].
  final String item;

  /// The prompt; Y says it again.
  final List<String> ask;

  /// Shown above the choices, or null.
  final Show? stage;
  final List<Show> options;

  /// The right choice's place in [options].
  final int answer;

  /// After choice [chosen], a wrong one: what it was, then what is right
  /// and why.
  final List<Step> Function(int chosen) explain;

  /// Said after the right choice; names it once more.
  final List<String> praise;

  /// Before the item is asked for the very first time: [teachShow] with
  /// these said.
  final List<Step>? teach;
  final Show? teachShow;

  /// What is said as each choice is selected (a picture's word), or null.
  final List<List<String>>? focus;
}
