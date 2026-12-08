import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/listen_timer/domain/timer_left.dart';
import '../backend/backend_providers.dart';
import '../backend/models.dart';
import '../l10n/language.dart';
import '../theme/app_theme.dart';

/// Screens below the status bar start this far down.
const statusBarHeight = 28.0;

/// Time at the top left, then the listening timer's time left while one
/// runs; at the top right a Bluetooth mark while a Bluetooth device plays,
/// then Wi-Fi. Opaque, so screens slide under it.
/// Redraws once a minute (the timer: each second) and on status changes;
/// not while the screen sleeps.
class StatusBar extends ConsumerWidget {
  const StatusBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(deviceStatusProvider);
    final timerLeft = ref.watch(timerLeftProvider);
    final style = HelmaStyle.of(context);
    final text = style.statusText.copyWith(
      decoration: TextDecoration.none,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Container(
      height: statusBarHeight,
      color: style.statusBackground,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          // The Pi has no clock battery: hidden until the clock is synced.
          if (status.clockSet) _Clock(utcOffset: status.utcOffset),
          if (timerLeft != null) ...[
            if (status.clockSet) const SizedBox(width: 14),
            Icon(Icons.timer_rounded, size: 18, color: text.color),
            const SizedBox(width: 4),
            Text(
              shortLength(timerLeft, context.l10n),
              key: const ValueKey('timer-left'),
              style: text,
            ),
          ],
          const Spacer(),
          if (status.audio == AudioRoute.bluetooth) ...[
            KeyedSubtree(
              key: const ValueKey('bluetooth-mark'),
              child: style.bluetoothMark(style.statusText.color ?? style.text),
            ),
            const SizedBox(width: 10),
          ],
          Icon(
            _wifiIcon(status),
            size: 20,
            color: status.wifi == WifiState.connected
                ? style.statusText.color
                : style.dim,
          ),
        ],
      ),
    );
  }

  static IconData _wifiIcon(DeviceStatus s) => switch (s.wifi) {
    WifiState.connected => switch (s.bars) {
      >= 4 => Icons.signal_wifi_4_bar,
      3 => Icons.network_wifi_3_bar,
      2 => Icons.network_wifi_2_bar,
      _ => Icons.network_wifi_1_bar,
    },
    WifiState.searching => Icons.wifi_find,
    WifiState.disconnected || WifiState.off => Icons.wifi_off,
  };
}

class _Clock extends StatefulWidget {
  const _Clock({required this.utcOffset});

  /// See [DeviceStatus.utcOffset].
  final int? utcOffset;

  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  Timer? _tick;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _schedule();
  }

  /// One timer to the next full minute; none while the screen sleeps.
  void _schedule() {
    _tick?.cancel();
    _tick = null;
    if (!TickerMode.valuesOf(context).enabled) return;
    final now = DateTime.now();
    final next = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute + 1,
    );
    _tick = Timer(next.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _schedule();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final offset = widget.utcOffset;
    final now = offset == null
        ? DateTime.now()
        : DateTime.now().toUtc().add(Duration(minutes: offset));
    String two(int v) => v.toString().padLeft(2, '0');
    return Text(
      '${two(now.hour)}:${two(now.minute)}',
      // Outside any Material: no fallback underline.
      style: HelmaStyle.of(context).statusText.copyWith(
        decoration: TextDecoration.none,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
