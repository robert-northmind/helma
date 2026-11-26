import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/input/pad_listener.dart';
import '../../../core/router/app_router.dart';
import '../domain/games.dart';
import '../domain/learn_providers.dart';
import '../domain/task.dart';
import 'learn_look.dart';
import 'quiz_view_model.dart';
import 'show_view.dart';

/// A choosing game: something shown, a spoken question, and two or three
/// cards to pick from with left/right and A.
class QuizScreen extends ConsumerWidget {
  const QuizScreen({super.key, required this.game});
  final LearnGame game;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(quizViewModelProvider(game));
    final QuizActions actions = ref.read(quizViewModelProvider(game).notifier);
    final done = state.phase == QuizPhase.done;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.left:
          actions.move(-1);
        case PadAction.right:
          actions.move(1);
        case PadAction.a:
          done
              ? leaveRound(context, visitOver: state.visitOver)
              : actions.confirm();
        case PadAction.y:
          actions.hearAgain();
        case PadAction.b:
          done
              ? leaveRound(context, visitOver: state.visitOver)
              : goBack(context);
        // The game keeps the screen: no now playing over it.
        case PadAction.x || PadAction.up || PadAction.down:
          break;
        default:
          return false;
      }
      return true;
    }

    return PadListener(
      onAction: onAction,
      child: LearnPage(
        hints: gameHints,
        child: done
            ? RoundDone(
                rounds: ref.watch(learnVisitProvider),
                of: roundsPerVisit,
              )
            : _Question(state: state),
      ),
    );
  }
}

/// After a round: back to the games, or home when the visit is over.
void leaveRound(BuildContext context, {required bool visitOver}) =>
    visitOver ? goHome(context) : goBack(context);

class _Question extends StatelessWidget {
  const _Question({required this.state});
  final QuizState state;

  @override
  Widget build(BuildContext context) {
    final task = state.task;
    final teaching = state.phase == QuizPhase.teach;
    final stage = teaching ? task.teachShow : task.stage;
    return Column(
      children: [
        const SizedBox(height: 16),
        Pips(total: state.total, done: state.index),
        if (stage != null)
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(40, 14, 40, teaching ? 40 : 14),
              child: Center(child: ShowView(stage, mark: state.mark)),
            ),
          ),
        if (!teaching)
          SizedBox(
            // Without a stage the cards are the whole picture.
            height: stage == null ? 300 : 176,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final (i, option) in task.options.indexed) ...[
                    if (i > 0) const SizedBox(width: 20),
                    Flexible(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: stage == null && task.options.length == 2
                              ? 270
                              : 190,
                        ),
                        child: ChoiceCard(
                          selected:
                              state.phase == QuizPhase.ask &&
                              i == state.selected,
                          lit: state.lit == i,
                          gone: state.gone.contains(i),
                          child: Center(
                            child: ShowView(
                              option,
                              // A row of things counted aloud in place.
                              mark: option is ShowDots ? null : state.mark,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (stage == null) const Spacer(),
      ],
    );
  }
}
