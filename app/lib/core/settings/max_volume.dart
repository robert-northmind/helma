import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backend/backend_providers.dart';
import '../backend/models.dart';

/// The loudest the device plays through the speaker, through headphones on
/// the jack and through a Bluetooth device, and which of speaker and
/// headphones is in use: Parent mode → Max volume. The device service keeps
/// them and holds both players, local files and Spotify, at the one that
/// applies ([VolumeLimits.inUse]: Bluetooth's while a Bluetooth device
/// plays); the case's wheel turns down from there. Loaded when Parent mode
/// first shows it, and [VolumeLimits.inUse] read again when the sound moves
/// to or from Bluetooth; a missing or unreadable one gives the service's own
/// defaults.
final maxVolumeProvider =
    AsyncNotifierProvider<MaxVolumeNotifier, VolumeLimits>(
      MaxVolumeNotifier.new,
    );

class MaxVolumeNotifier extends AsyncNotifier<VolumeLimits> {
  /// What left/right step by and stop at.
  static const step = 10, lowest = 10, highest = 100;

  @override
  Future<VolumeLimits> build() async {
    ref.listen(
      deviceStatusProvider.select((s) => s.audio),
      (_, _) => _readInUse(),
    );
    try {
      return await ref.watch(playerBackendProvider).volumeLimits() ??
          const VolumeLimits();
    } on Object catch (e) {
      debugPrint('max volume: $e');
      return const VolumeLimits();
    }
  }

  VolumeLimits get current => state.value ?? const VolumeLimits();

  /// The sound moved: which max applies now, keeping the rest as shown.
  Future<void> _readInUse() async {
    if (state.value == null) return;
    try {
      final fresh = await ref.read(playerBackendProvider).volumeLimits();
      if (fresh == null || !ref.mounted || fresh.inUse == current.inUse) {
        return;
      }
      state = AsyncData(current.copyWith(inUse: fresh.inUse));
    } on Object catch (e) {
      debugPrint('max volume: $e');
    }
  }

  /// Speaker ↔ headphones.
  void switchOutput() => _set(
    current.copyWith(
      active: current.active == VolumeOutput.speaker
          ? VolumeOutput.headphones
          : VolumeOutput.speaker,
    ),
  );

  /// [output]'s max a [step] up or, with a negative [delta], down; stops at
  /// [lowest] and [highest].
  void change(VolumeOutput output, int delta) {
    final percent = (current.percent(output) ~/ step * step + delta.sign * step)
        .clamp(lowest, highest);
    _set(switch (output) {
      VolumeOutput.speaker => current.copyWith(speaker: percent),
      VolumeOutput.headphones => current.copyWith(headphones: percent),
      VolumeOutput.bluetooth => current.copyWith(bluetooth: percent),
    });
  }

  void _set(VolumeLimits limits) {
    if (limits == current) return;
    state = AsyncData(limits);
    _save();
  }

  var _saving = false;

  /// One write at a time, then the latest if it changed meanwhile, so
  /// quick presses can't store an older value than the one shown.
  Future<void> _save() async {
    if (_saving) return;
    _saving = true;
    final backend = ref.read(playerBackendProvider);
    VolumeLimits? tried;
    while (ref.mounted && current != tried) {
      tried = current;
      try {
        await backend.setVolumeLimits(tried);
      } on Object catch (e) {
        debugPrint('max volume: not saved: $e');
      }
    }
    _saving = false;
  }
}
