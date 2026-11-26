import 'dart:io';

import 'package:faro/faro.dart';
import 'package:flutter/widgets.dart';

import '../backend/models.dart';

/// Faro collector URL for the UI, from the environment (the UI's unit reads
/// `/var/lib/gpi/otel.env`). Unset or empty: no telemetry.
String? get faroCollectorUrl {
  final url = Platform.environment['GPI_FARO_UI_URL']?.trim();
  return url == null || url.isEmpty ? null : url;
}

/// The release's version (`0.1.0+42`): `GPI_RELEASE` from the environment (the units read
/// `/opt/gpi/current/release.env`, written by `scripts/deploy.sh`), else a
/// `--dart-define`, else the pubspec's version.
String get _release {
  final env = Platform.environment['GPI_RELEASE']?.trim();
  if (env != null && env.isNotEmpty) return env;
  return const String.fromEnvironment('GPI_RELEASE', defaultValue: '0.1.0');
}

var _on = false;

/// A span for a command the UI sends over the WebSocket; the service
/// continues the trace from the returned `traceparent`. Null when Faro is
/// off.
String? commandTraceparent(String type) {
  if (!_on) return null;
  final span = Faro().startSpanManual('command $type');
  // The command is fire-and-forget: the service's span holds the work.
  span.end();
  return span.traceparent;
}

/// A Spotify item didn't start and the UI said so.
void pushPlayFailure(PlayFailure failure) {
  if (!_on) return;
  Faro().pushEvent(
    'spotify_play_failed',
    attributes: {'reason': failure.reason.name, 'item': failure.itemId},
  );
}

/// Offline telemetry is cached on disk (`~/rum_log.json`, on the data
/// partition) and dropped when older than this.
const _offlineCacheFor = Duration(days: 3);

/// Runs [app] with Faro when [faroCollectorUrl] is set, else plainly.
Future<void> runWithTelemetry(Widget app) async {
  final url = faroCollectorUrl;
  if (url == null) {
    runApp(app);
    return;
  }
  WidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = FaroHttpOverrides(HttpOverrides.current);
  Faro().transports.add(OfflineTransport(maxCacheDuration: _offlineCacheFor));
  final config = FaroConfig(
    appName: 'gpi-ui',
    appVersion: _release,
    appEnv: 'home',
    namespace: 'gpi-player',
    // The app key is part of the collector URL.
    apiKey: '',
    collectorUrl: url,
    // Covers load once per screen and tell nothing.
    ignoreUrls: [RegExp(r'/covers/')],
  );
  await Faro().runApp(
    optionsConfiguration: config,
    appRunner: () {
      _on = true;
      _describeDevice(config);
      runApp(app);
    },
  );
}

/// Faro reads device and OS details only on Android and iOS and reports
/// `unknown` elsewhere. On the Pi they come from the device tree and
/// os-release.
void _describeDevice(FaroConfig config) {
  final device = LinuxDevice.read();
  if (device == null) return;
  final faro = Faro();
  faro.meta = Meta.fromJson({
    ...faro.meta.toJson(),
    'device': Device(
      manufacturer: device.manufacturer,
      modelIdentifier: device.modelIdentifier,
      modelName: device.modelName,
      brand: device.manufacturer,
      isPhysical: true,
    ).toJson(),
    'os': Os(
      name: device.osName,
      version: device.osVersion,
      detail: device.osDetail,
    ).toJson(),
  });
  // The same values as session attributes, which Faro filled with `unknown`.
  faro.meta.session?.attributes = {
    ...?faro.meta.session?.attributes,
    'device_manufacturer': device.manufacturer,
    'device_brand': device.manufacturer,
    'device_model': device.modelIdentifier,
    'device_model_name': device.modelName,
    'device_os': device.osName,
    'device_os_version': device.osVersion,
    'device_os_detail': device.osDetail,
  };
  // Sends the changed meta with the next batch.
  faro.setAppMeta(
    appName: config.appName,
    appEnv: config.appEnv,
    appVersion: config.appVersion ?? _release,
    namespace: config.namespace,
  );
}

/// What a Linux board says about itself.
class LinuxDevice {
  const LinuxDevice({
    required this.manufacturer,
    required this.modelIdentifier,
    required this.modelName,
    required this.osName,
    required this.osVersion,
    required this.osDetail,
  });

  /// "Raspberry Pi"
  final String manufacturer;

  /// The device tree's first compatible string: "raspberrypi,model-zero-2-w".
  final String modelIdentifier;

  /// "Raspberry Pi Zero 2 W Rev 1.0"
  final String modelName;

  /// "Debian GNU/Linux"
  final String osName;

  /// "13"
  final String osVersion;

  /// "Debian GNU/Linux 13 (trixie), kernel 6.18.60+rpt-rpi-v8"
  final String osDetail;

  /// Null where there is no device tree model (not a board, or not Linux).
  static LinuxDevice? read({String root = ''}) {
    if (root.isEmpty && !Platform.isLinux) return null;
    final model = _readNul('$root/proc/device-tree/model').firstOrNull;
    if (model == null) return null;
    final compatible = _readNul('$root/proc/device-tree/compatible');
    final osRelease = parseOsRelease(_read('$root/etc/os-release') ?? '');
    final kernel = _read('$root/proc/sys/kernel/osrelease')?.trim();
    final osName = osRelease['NAME'] ?? 'Linux';
    final pretty = osRelease['PRETTY_NAME'] ?? osName;
    return LinuxDevice(
      manufacturer: model.startsWith('Raspberry Pi')
          ? 'Raspberry Pi'
          : model.split(' ').first,
      modelIdentifier: compatible.firstOrNull ?? model,
      modelName: model,
      osName: osName,
      osVersion: osRelease['VERSION_ID'] ?? 'unknown',
      osDetail: kernel == null ? pretty : '$pretty, kernel $kernel',
    );
  }

  /// KEY=value lines, values optionally quoted.
  static Map<String, String> parseOsRelease(String text) => {
    for (final line in text.split('\n'))
      if (RegExp(r'^([A-Z_]+)=(.*)$').firstMatch(line.trim()) case final m?)
        m[1]!: m[2]!.replaceAll(RegExp(r'''^["']|["']$'''), ''),
  };

  static String? _read(String path) {
    try {
      return File(path).readAsStringSync();
    } on FileSystemException {
      return null;
    }
  }

  /// A device tree property: NUL-separated strings.
  static List<String> _readNul(String path) => (_read(path) ?? '')
      .split('\x00')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
}
