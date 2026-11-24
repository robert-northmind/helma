import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../../core/backend/models.dart';
import '../../../../core/theme/helma_style.dart';

/// Owns a [Progress] for [state], extrapolated locally from the last
/// update: it changes once a second only while playing and the screen is on
/// ([TickerMode], off while the screen sleeps). [builder] runs once per
/// state change, with null while [state] is null (nothing playing here);
/// the look listens to the progress only where it draws it.
class ProgressSource extends StatefulWidget {
  const ProgressSource({super.key, required this.state, required this.builder});
  final PlayerState? state;
  final Widget Function(
    BuildContext context,
    ValueListenable<Progress>? progress,
  )
  builder;

  @override
  State<ProgressSource> createState() => _ProgressSourceState();
}

class _ProgressSourceState extends State<ProgressSource> {
  late final _progress = ValueNotifier(_now());
  Timer? _tick;

  Progress _now() => switch (widget.state) {
    final s? => Progress(s.positionAt(DateTime.now()), s.duration),
    null => const Progress(Duration.zero, Duration.zero),
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ProgressSource old) {
    super.didUpdateWidget(old);
    _progress.value = _now();
    _sync();
  }

  void _sync() {
    _tick?.cancel();
    _tick =
        (widget.state?.playing ?? false) && TickerMode.valuesOf(context).enabled
        ? Timer.periodic(
            const Duration(seconds: 1),
            (_) => _progress.value = _now(),
          )
        : null;
  }

  @override
  void dispose() {
    _tick?.cancel();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.state == null ? null : _progress);
}
