import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backend/player_backend.dart';
import 'stored_choice.dart';

/// The loudest the device plays, picked under Parent mode → Max volume.
/// [percent] is what the device service stores (its `volume_cap` setting)
/// and holds both players at, local files and Spotify; the case's wheel
/// turns down from there.
enum MaxVolume {
  percent40(40),
  percent50(50),
  percent60(60),
  percent70(70),
  percent80(80),
  percent90(90),
  percent100(100);

  const MaxVolume(this.percent);
  final int percent;

  /// The service's own default, for a fresh device.
  static const fallback = percent70;

  /// The choice for [percent]; a value set some other way shows as the
  /// closest choice.
  static MaxVolume byPercent(int? percent) {
    if (percent == null) return fallback;
    return values.reduce(
      (a, b) =>
          (a.percent - percent).abs() <= (b.percent - percent).abs() ? a : b,
    );
  }

  String get label => '$percent %';
}

/// The current max volume: loaded when Parent mode first shows it, changed
/// there and saved back.
final maxVolumeProvider = AsyncNotifierProvider<MaxVolumeNotifier, MaxVolume>(
  MaxVolumeNotifier.new,
);

class MaxVolumeNotifier extends StoredChoiceNotifier<MaxVolume> {
  @override
  List<MaxVolume> get all => MaxVolume.values;

  @override
  MaxVolume get fallback => MaxVolume.fallback;

  @override
  String get name => 'max volume';

  /// From 40 % up to 100 % and no further.
  @override
  bool get wraps => false;

  @override
  Future<MaxVolume> load(PlayerBackend backend) async =>
      MaxVolume.byPercent(await backend.maxVolume());

  @override
  Future<void> store(PlayerBackend backend, MaxVolume value) =>
      backend.setMaxVolume(value.percent);
}
