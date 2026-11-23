import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../backend/models.dart';
import '../ui/cover.dart';
import '../ui/input.dart';
import '../ui/theme.dart';

/// Tap left/right to skip tracks; hold to seek, faster the longer it's held.
class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  static const holdAfter = Duration(milliseconds: 400);
  static const seekEvery = Duration(milliseconds: 250);

  Timer? _hold;
  PadAction? _held;
  var _seeks = 0;

  /// Seconds per step: 20x speed at first, 60x after 2 s, 120x after 5 s.
  static int _step(int n) => n < 8 ? 5 : (n < 20 ? 15 : 30);

  bool _onAction(PadAction a) {
    final backend = AppScope.of(context).backend;
    switch (a) {
      case PadAction.a || PadAction.start:
        backend.togglePause();
      case PadAction.left || PadAction.right:
        _hold?.cancel();
        _held = a;
        _seeks = 0;
        _hold = Timer(holdAfter, () {
          _seek();
          _hold = Timer.periodic(seekEvery, (_) => _seek());
        });
      case PadAction.b:
        Navigator.of(context).pop();
      case PadAction.home:
        goToLibrary(context);
      default:
        return false;
    }
    return true;
  }

  void _seek() {
    final sign = _held == PadAction.left ? -1 : 1;
    AppScope.of(context).backend
        .seekBy(Duration(seconds: sign * _step(_seeks++)));
  }

  void _onRelease(PadAction a) {
    if (a != _held) return;
    _hold?.cancel();
    _held = null;
    if (_seeks > 0) return; // was a hold
    final backend = AppScope.of(context).backend;
    a == PadAction.left ? backend.previousTrack() : backend.nextTrack();
  }

  @override
  void dispose() {
    _hold?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final backend = scope.backend;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: PadListener(
        onAction: _onAction,
        onRelease: _onRelease,
        child: ValueListenableBuilder(
          valueListenable: backend.state,
          builder: (context, state, _) {
            final item = scope.library.value
                .where((i) => i.id == state.itemId)
                .firstOrNull;
            if (item == null) {
              return Center(
                child: Text('Nothing played yet', style: text.titleLarge),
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
