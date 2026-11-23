import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../backend/models.dart';
import '../ui/cover.dart';
import '../ui/input.dart';
import '../ui/theme.dart';

class NowPlayingScreen extends StatelessWidget {
  const NowPlayingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final backend = scope.backend;
    final text = Theme.of(context).textTheme;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.a || PadAction.start:
          backend.togglePause();
        case PadAction.left:
          backend.previousTrack();
        case PadAction.right:
          backend.nextTrack();
        case PadAction.b || PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    return Scaffold(
      body: PadListener(
        onAction: onAction,
        child: ValueListenableBuilder(
          valueListenable: backend.state,
          builder: (context, state, _) {
            final item = scope.library.value
                .where((i) => i.id == state.itemId)
                .firstOrNull;
            if (item == null) {
              return Center(
                child: Text('Nothing playing', style: text.titleLarge),
              );
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(32, 40, 32, 28),
              child: Column(
                children: [
                  Row(
                    children: [
                      Cover(item: item, size: 220),
                      const SizedBox(width: 28),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: text.headlineMedium,
                              maxLines: 2,
                            ),
                            const SizedBox(height: 12),
                            Text(state.trackTitle, style: text.titleLarge),
                            const SizedBox(height: 4),
                            Text(
                              '${state.trackIndex + 1} of ${state.trackCount}',
                              style: text.bodyMedium,
                            ),
                            const SizedBox(height: 24),
                            Icon(
                              state.playing
                                  ? Icons.pause_circle_filled_rounded
                                  : Icons.play_circle_fill_rounded,
                              size: 88,
                              color: Palette.accent,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  _Progress(state: state),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Progress bar extrapolated locally from the last state; ticks once a
/// second only while playing.
class _Progress extends StatefulWidget {
  const _Progress({required this.state});
  final PlayerState state;

  @override
  State<_Progress> createState() => _ProgressState();
}

class _ProgressState extends State<_Progress> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_Progress old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    _tick?.cancel();
    _tick = widget.state.playing
        ? Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}))
        : null;
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final pos = s.positionAt(DateTime.now());
    final total = s.duration.inMilliseconds;
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : pos.inMilliseconds / total,
            minHeight: 12,
            color: Palette.accent,
            backgroundColor: Palette.surface,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(_fmt(pos), style: text.bodyMedium),
            Text(_fmt(s.duration), style: text.bodyMedium),
          ],
        ),
      ],
    );
  }

  static String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}
