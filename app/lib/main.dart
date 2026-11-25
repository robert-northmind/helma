import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/debug/screenshot_extension.dart';
import 'core/telemetry/faro_setup.dart';

/// `--dart-define=GPI_FRAME_LOG=true` prints frame build/raster times, to
/// check animations on the device.
const _frameLog = bool.fromEnvironment('GPI_FRAME_LOG');

void main() {
  if (_frameLog) {
    WidgetsFlutterBinding.ensureInitialized();
    SchedulerBinding.instance.addTimingsCallback(_logFrames);
  }
  registerScreenshotExtension();
  runWithTelemetry(const ProviderScope(child: GpiApp()));
}

void _logFrames(List<FrameTiming> timings) {
  int ms(Duration d) => d.inMicroseconds ~/ 1000;
  final build = timings.map((t) => ms(t.buildDuration)).join(',');
  final raster = timings.map((t) => ms(t.rasterDuration)).join(',');
  debugPrint('frames=${timings.length} build_ms=[$build] raster_ms=[$raster]');
}
