import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../l10n/app_localizations.dart';

/// Time left on the listening timer, updated every second; null when none
/// runs. Doesn't tick while the screen sleeps.
final timerLeftProvider = NotifierProvider<TimerLeft, Duration?>(TimerLeft.new);

class TimerLeft extends Notifier<Duration?> {
  Timer? _tick;

  @override
  Duration? build() {
    final timer = ref.watch(listenTimerProvider);
    final screenOn = ref.watch(screenOnProvider);
    _tick?.cancel();
    ref.onDispose(() => _tick?.cancel());
    final left = timer.leftAt(DateTime.now());
    if (left != null && left > Duration.zero && screenOn) {
      _tick = Timer.periodic(const Duration(seconds: 1), (t) {
        final now = timer.leftAt(DateTime.now());
        state = now;
        if (now == null || now == Duration.zero) t.cancel();
      });
    }
    return left;
  }
}

/// "18 min" (rounded up), under a minute "45 sec".
String shortLength(Duration left, AppLocalizations l10n) {
  final seconds = (left.inMilliseconds / 1000).ceil();
  return seconds >= 60
      ? l10n.minutesShort((seconds / 60).ceil())
      : l10n.secondsShort(seconds);
}
