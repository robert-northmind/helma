import 'dart:async';

import 'package:flutter/widgets.dart';

/// Rebuilds [builder] with a frame count every [every], for low-rate
/// animations (a blinking label, a bobbing cursor, turning reels) that cost
/// a few frames a second instead of 60. Stops while the screen sleeps
/// ([TickerMode]) or when [running] is false, and then shows frame 0.
class Pulse extends StatefulWidget {
  const Pulse({
    super.key,
    required this.every,
    required this.builder,
    this.running = true,
  });

  final Duration every;
  final bool running;
  final Widget Function(BuildContext context, int frame) builder;

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> {
  Timer? _timer;
  var _frame = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Pulse old) {
    super.didUpdateWidget(old);
    if (old.every != widget.every || old.running != widget.running) _sync();
  }

  void _sync() {
    _timer?.cancel();
    _timer = widget.running && TickerMode.valuesOf(context).enabled
        ? Timer.periodic(widget.every, (_) => setState(() => _frame++))
        : null;
    // Stopped: back to the resting frame, not wherever it was.
    if (_timer == null) _frame = 0;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: widget.builder(context, _frame));
}
