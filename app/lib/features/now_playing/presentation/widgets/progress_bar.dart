import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/backend/models.dart';
import '../../../../core/theme/app_theme.dart';

/// Progress bar extrapolated locally from the last state; ticks once a
/// second only while playing and the screen is on ([TickerMode], off while
/// the screen sleeps).
class ProgressBar extends StatefulWidget {
  const ProgressBar({super.key, required this.state});
  final PlayerState state;

  @override
  State<ProgressBar> createState() => _ProgressBarState();
}

class _ProgressBarState extends State<ProgressBar> {
  Timer? _tick;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ProgressBar old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    _tick?.cancel();
    _tick = widget.state.playing && TickerMode.valuesOf(context).enabled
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
            Text(formatDuration(pos), style: text.bodyMedium),
            Text(formatDuration(s.duration), style: text.bodyMedium),
          ],
        ),
      ],
    );
  }
}

/// m:ss, e.g. 4:07.
String formatDuration(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
