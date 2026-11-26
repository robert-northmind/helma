import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/input/pad_listener.dart';
import '../../../core/router/app_router.dart';
import '../domain/learn_providers.dart';
import '../domain/number_track.dart';
import 'learn_look.dart';
import 'number_track_view_model.dart';
import 'quiz_screen.dart';

/// The number track game: A rolls the die, right steps, every square is
/// named.
class NumberTrackScreen extends ConsumerWidget {
  const NumberTrackScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final game = ref.watch(numberTrackViewModelProvider);
    final NumberTrackActions actions = ref.read(
      numberTrackViewModelProvider.notifier,
    );
    final done = game.phase == TrackPhase.done;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.a:
          done
              ? leaveRound(context, visitOver: game.visitOver)
              : actions.confirm();
        case PadAction.right:
          actions.forward();
        case PadAction.y:
          actions.hearAgain();
        case PadAction.b:
          done
              ? leaveRound(context, visitOver: game.visitOver)
              : goBack(context);
        case PadAction.x || PadAction.left || PadAction.up || PadAction.down:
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
        child: Column(
          children: [
            Expanded(
              child: done
                  ? RoundDone(
                      rounds: ref.watch(learnVisitProvider),
                      of: roundsPerVisit,
                    )
                  : _Turn(game: game),
            ),
            _Track(game: game),
            const SizedBox(height: 26),
          ],
        ),
      ),
    );
  }
}

/// The die, and under it what to press: A to roll, or an arrow for each
/// step still to take.
class _Turn extends StatelessWidget {
  const _Turn({required this.game});
  final NumberTrack game;

  @override
  Widget build(BuildContext context) {
    final moving = game.phase == TrackPhase.move;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          height: 190,
          child: Center(
            child: game.phase == TrackPhase.rolling
                ? _Tumble(lands: game.rolled)
                // Lands with a small bounce.
                : TweenAnimationBuilder<double>(
                    key: ValueKey((game.position, game.rolled, moving)),
                    tween: Tween(begin: moving ? 1.18 : 1, end: 1),
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    builder: (_, scale, child) =>
                        Transform.scale(scale: scale, child: child),
                    child: _Die(
                      // Waiting for a roll it shows what it showed last.
                      game.rolled == 0 ? 1 : game.rolled,
                      lit: moving,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 48,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (moving)
                for (var i = 0; i < game.rolled; i++)
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 48,
                    color: i < game.rolled - game.stepsLeft
                        ? LearnLook.faint
                        : LearnLook.tomato,
                  )
              else if (game.phase == TrackPhase.roll)
                const PadBadge('A', size: 44),
            ],
          ),
        ),
      ],
    );
  }
}

/// The die in the air: it hops, turns over twice and flickers between
/// its two faces, ending on [lands].
class _Tumble extends StatelessWidget {
  const _Tumble({required this.lands});
  final int lands;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 750),
    builder: (_, t, _) {
      final flips = (t * 7).floor();
      return Transform.translate(
        offset: Offset(0, -46 * sin(t * pi * 2).abs() * (1 - t)),
        child: Transform.rotate(
          angle: Curves.easeOut.transform(t) * 4 * pi,
          child: _Die(t > 0.85 || flips.isOdd ? lands : 3 - lands),
        ),
      );
    },
  );
}

/// A die with only ones and twos on it. [lit]: yellow while its steps are
/// taken.
class _Die extends StatelessWidget {
  const _Die(this.face, {this.lit = false});
  final int face;
  final bool lit;

  @override
  Widget build(BuildContext context) => Container(
    width: 124,
    height: 124,
    decoration: BoxDecoration(
      color: lit ? LearnLook.sun : LearnLook.card,
      borderRadius: BorderRadius.circular(26),
      border: Border.all(color: LearnLook.ink, width: 6),
      boxShadow: const [
        BoxShadow(color: LearnLook.faint, offset: Offset(0, 8)),
      ],
    ),
    child: Stack(
      children: [
        for (final at
            in face == 1
                ? const [Alignment.center]
                : const [Alignment(-0.5, -0.5), Alignment(0.5, 0.5)])
          Align(
            alignment: at,
            child: Container(
              width: 26,
              height: 26,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: LearnLook.ink,
              ),
            ),
          ),
      ],
    ),
  );
}

/// The start and the squares 1–10 in a straight row, left to right, with
/// the marker above its square.
class _Track extends StatelessWidget {
  const _Track({required this.game});
  final NumberTrack game;

  static const _cell = 50.0;
  static const _gap = 6.0;
  static const _marker = 46.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: (NumberTrack.last + 1) * _cell + NumberTrack.last * _gap,
    height: _marker + 6 + _cell,
    child: Stack(
      children: [
        AnimatedPositioned(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          left: game.position * (_cell + _gap) + (_cell - _marker) / 2,
          top: 0,
          child: const Buddy(size: _marker),
        ),
        for (var n = 0; n <= NumberTrack.last; n++)
          Positioned(
            left: n * (_cell + _gap),
            top: _marker + 6,
            child: Container(
              width: _cell,
              height: _cell,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: n == 0
                    ? null
                    : n == game.position
                    ? LearnLook.sun
                    : n < game.position
                    ? const Color(0xFFFFE7A8)
                    : LearnLook.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: n == 0 ? LearnLook.faint : LearnLook.ink,
                  width: 3,
                ),
              ),
              // The start is an empty square.
              child: n == 0 ? null : Text('$n', style: LearnLook.type(28)),
            ),
          ),
      ],
    ),
  );
}
