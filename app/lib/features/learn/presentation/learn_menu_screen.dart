import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../domain/games.dart';
import '../domain/learn_providers.dart';
import '../domain/speaker.dart';
import '../domain/task.dart';
import '../domain/words.dart';
import 'learn_look.dart';
import 'show_view.dart';

/// What each game's card shows: a picture of it and its topic's colour.
const _cards = {
  LearnGame.count: (ShowDots(3, picture: 'apple'), LearnLook.sun),
  LearnGame.track: (ShowRow(1, 2), LearnLook.sun),
  LearnGame.next: (ShowRow(4, 4), LearnLook.sun),
  LearnGame.more: (ShowDots(7), LearnLook.sun),
  LearnGame.clock: (ShowClock(3), LearnLook.sky),
  LearnGame.set: (ShowClock(7, half: true), LearnLook.sky),
  LearnGame.letters: (ShowLetter('M'), LearnLook.tomato),
  LearnGame.first: (ShowPicture('moon'), LearnLook.tomato),
};

const _columns = 4;

/// The Learn screen: the games, four to a row. Opening it starts a visit:
/// playback pauses, the paper opens up from the middle, and the games say
/// hello. Each game's name is said as the cursor reaches it. Y goes to the
/// next language the games speak (its flag and name are at the bottom), for this visit
/// and until the app restarts; the player's own language stays.
class LearnMenuScreen extends ConsumerStatefulWidget {
  const LearnMenuScreen({super.key});

  @override
  ConsumerState<LearnMenuScreen> createState() => _LearnMenuScreenState();
}

class _LearnMenuScreenState extends ConsumerState<LearnMenuScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _opening = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..forward();

  /// The game the cursor is on; -1 until the first press, which goes to
  /// the first game and says its name.
  int _selected = -1;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      ref.read(learnVisitProvider.notifier).start();
      // Read now, so it is there when a game opens.
      ref.read(learnProgressProvider);
      // The games' voice and a story don't talk over each other.
      final backend = ref.read(playerBackendProvider);
      if (backend.state.value.playing) backend.togglePause();
      ref.read(speakerProvider).say(const ['fx_start', 'menu']);
    });
  }

  @override
  void dispose() {
    _opening.dispose();
    super.dispose();
  }

  void _move(int delta) {
    final to = _selected < 0 ? 0 : _selected + delta;
    if (to < 0 || to >= LearnGame.values.length) return;
    setState(() => _selected = to);
    ref.read(speakerProvider).say([LearnGame.values[to].nameClip]);
  }

  bool _onAction(PadAction a) {
    switch (a) {
      case PadAction.left:
        _move(-1);
      case PadAction.right:
        _move(1);
      case PadAction.up:
        _move(-_columns);
      case PadAction.down:
        _move(_columns);
      case PadAction.a when _selected >= 0:
        context.go(Routes.learnGame(LearnGame.values[_selected]));
      case PadAction.y:
        // The new language says hello, so a child hears what changed.
        ref.read(learnLanguageProvider.notifier).next();
        ref.read(speakerProvider).say([
          'menu',
          if (_selected >= 0) LearnGame.values[_selected].nameClip,
        ]);
      case PadAction.a:
        ref.read(speakerProvider).say([
          'menu',
          if (_selected >= 0) LearnGame.values[_selected].nameClip,
        ]);
      case PadAction.b:
        ref.read(speakerProvider).stop();
        goBack(context);
      case PadAction.x:
        break;
      default:
        return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => PadListener(
    onAction: _onAction,
    child: Stack(
      fit: StackFit.expand,
      children: [
        LearnPage(
          hints: [
            _LanguagePicker(ref.watch(learnLanguageProvider)),
            const LearnHint('A', Icons.play_arrow_rounded),
            const LearnHint('B', Icons.arrow_back_rounded),
          ],
          child: Column(
            children: [
              const SizedBox(height: 14),
              const Buddy(size: 58),
              const SizedBox(height: 14),
              for (var row = 0; row * _columns < LearnGame.values.length; row++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final game
                          in LearnGame.values
                              .skip(row * _columns)
                              .take(_columns))
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: SizedBox(
                            width: 136,
                            height: 150,
                            child: _GameCard(
                              game: game,
                              selected: game.index == _selected,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        // Opening: dark, with the paper growing from the middle.
        AnimatedBuilder(
          animation: _opening,
          builder: (_, _) => _opening.isCompleted
              ? const SizedBox()
              : IgnorePointer(
                  child: CustomPaint(
                    painter: _Iris(Curves.easeInOut.transform(_opening.value)),
                  ),
                ),
        ),
      ],
    ),
  );
}

/// The language the games speak, as its flag and name; Y goes to the
/// next.
class _LanguagePicker extends StatelessWidget {
  const _LanguagePicker(this.current);
  final Language current;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const PadBadge('Y', size: 26),
      const SizedBox(width: 6),
      Image.asset(
        'assets/learn/flags/${current.code}.png',
        width: 34,
        height: 34,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => const SizedBox(width: 34, height: 34),
      ),
      const SizedBox(width: 6),
      Text(current.name, style: LearnLook.type(16)),
    ],
  );
}

class _GameCard extends ConsumerWidget {
  const _GameCard({required this.game, required this.selected});
  final LearnGame game;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = learnWords[ref.watch(learnLanguageProvider).code]!.gameNames;
    final (show, color) = _cards[game]!;
    return ChoiceCard(
      selected: selected,
      band: color,
      child: Column(
        children: [
          Expanded(child: Center(child: ShowView(show))),
          const SizedBox(height: 4),
          // Its name, for a grown-up reading along.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(names[game.index], style: LearnLook.type(15)),
          ),
        ],
      ),
    );
  }
}

/// Dark everywhere but a growing hole in the middle.
class _Iris extends CustomPainter {
  const _Iris(this.open);
  final double open;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = Path()
      ..addOval(
        Rect.fromCircle(
          center: size.center(Offset.zero),
          radius: open * size.longestSide * 0.7,
        ),
      );
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        hole,
      ),
      Paint()..color = LearnLook.ink,
    );
  }

  @override
  bool shouldRepaint(_Iris old) => old.open != open;
}
