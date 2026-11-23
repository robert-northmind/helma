import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backend/backend_providers.dart';
import '../backend/models.dart';
import '../theme/app_theme.dart';

/// Screens below the status bar start this far down.
const statusBarHeight = 28.0;

/// Time at the top left, Wi-Fi at the top right. Opaque, so screens slide
/// under it. Redraws once a minute and on status changes; not while the
/// screen sleeps.
class StatusBar extends ConsumerWidget {
  const StatusBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(deviceStatusProvider);
    return Container(
      height: statusBarHeight,
      color: Palette.background,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          // The Pi has no clock battery: hidden until the clock is synced.
          if (status.clockSet) const _Clock(),
          const Spacer(),
          Icon(_wifiIcon(status), size: 20, color: _wifiColor(status)),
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

  static Color _wifiColor(DeviceStatus s) =>
      s.wifi == WifiState.connected ? Palette.text : Palette.dim;
}

class _Clock extends StatefulWidget {
  const _Clock();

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
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return Text(
      '${two(now.hour)}:${two(now.minute)}',
      // Outside any Material: take the theme's style, not the default.
      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
        fontWeight: FontWeight.w700,
        color: Palette.text,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
