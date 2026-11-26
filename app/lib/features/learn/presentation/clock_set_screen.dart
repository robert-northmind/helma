import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/input/pad_listener.dart';
import '../../../core/router/app_router.dart';
import '../domain/learn_providers.dart';
import 'clock_set_view_model.dart';
import 'learn_look.dart';
import 'quiz_screen.dart';
import 'show_view.dart';

/// Setting the clock: left and right turn the hands, A says "that's it".
class ClockSetScreen extends ConsumerWidget {
  const ClockSetScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(clockSetViewModelProvider);
    final ClockSetActions actions = ref.read(
      clockSetViewModelProvider.notifier,
    );
    final done = state.phase == SetPhase.done;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.left:
          actions.turn(-1);
        case PadAction.right:
          actions.turn(1);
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
        case PadAction.x || PadAction.up || PadAction.down:
          break;
        default:
          return false;
      }
      return true;
    }

    final right = state.phase == SetPhase.right;
    return PadListener(
      onAction: onAction,
      child: LearnPage(
        hints: gameHints,
        child: done
            ? RoundDone(
                rounds: ref.watch(learnVisitProvider),
                of: roundsPerVisit,
              )
            : Column(
                children: [
                  const SizedBox(height: 16),
                  Pips(total: state.total, done: state.index),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.arrow_back_rounded,
                          size: 56,
                          color: LearnLook.ink,
                        ),
                        const SizedBox(width: 20),
                        Container(
                          margin: const EdgeInsets.symmetric(vertical: 14),
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: right ? LearnLook.teal : null,
                          ),
                          // The hands sweep from one time to the next.
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(end: state.minutes.toDouble()),
                            duration: const Duration(milliseconds: 350),
                            curve: Curves.easeInOut,
                            builder: (_, minutes, _) =>
                                ClockFace(minutes: minutes),
                          ),
                        ),
                        const SizedBox(width: 20),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          size: 56,
                          color: LearnLook.ink,
                        ),
                      ],
                    ),
                  ),
                  const PadBadge('A', size: 40),
                  const SizedBox(height: 6),
                ],
              ),
      ),
    );
  }
}
