import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/themed_page.dart';
import '../domain/games.dart';
import '../domain/learn_providers.dart';

/// The games' names for a parent. German, like the games.
const gameNames = {
  LearnGame.count: 'Wie viele?',
  LearnGame.track: 'Zahlenweg',
  LearnGame.next: 'Was kommt danach?',
  LearnGame.more: 'Wo sind mehr?',
  LearnGame.clock: 'Welche Uhr?',
  LearnGame.set: 'Uhr stellen',
  LearnGame.letters: 'Buchstaben',
  LearnGame.first: 'Womit fängt es an?',
};

/// Parent mode → Learn: for each game how much the child knows and is
/// practising, and things to try together away from the device. Nothing
/// to pick; up/down scroll.
class LearnProgressScreen extends ConsumerStatefulWidget {
  const LearnProgressScreen({super.key});

  @override
  ConsumerState<LearnProgressScreen> createState() =>
      _LearnProgressScreenState();
}

class _LearnProgressScreenState extends ConsumerState<LearnProgressScreen> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scrollBy(double delta) {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    _scroll.animateTo(
      (p.pixels + delta).clamp(p.minScrollExtent, p.maxScrollExtent),
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final progress = ref.watch(learnProgressProvider);
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.up:
          _scrollBy(-60);
        case PadAction.down:
          _scrollBy(60);
        case PadAction.b:
          goBack(context);
        case PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    return ThemedPage(
      quiet: true,
      child: PadListener(
        onAction: onAction,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.learn, style: style.screenTitle),
              const SizedBox(height: 12),
              Expanded(
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final game in LearnGame.values)
                        // The number track has nothing to get right.
                        if (ladderOf(game) case final ladder
                            when ladder.isNotEmpty)
                          style.listRow(
                            icon: Icons.school_rounded,
                            label: gameNames[game]!,
                            selected: false,
                            value: RowDetail(
                              ladder.any(progress.seen)
                                  ? l10n.learnCounts(
                                      ladder.where(progress.known).length,
                                      ladder.where(progress.practising).length,
                                    )
                                  : l10n.learnNotPlayed,
                            ),
                          ),
                      const SizedBox(height: 18),
                      Text(l10n.learnTryTogether, style: style.title),
                      for (final tip in [
                        l10n.learnTipTogether,
                        l10n.learnTipCount,
                        l10n.learnTipClock,
                        l10n.learnTipLetters,
                      ])
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(tip, style: style.body),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
