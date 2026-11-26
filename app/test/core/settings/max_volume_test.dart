import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/settings/max_volume.dart';

void main() {
  test('each output has its own max; steps stop at 10 and 100', () async {
    final backend = FakeBackend(latency: Duration.zero);
    final container = ProviderContainer(
      overrides: [playerBackendProvider.overrideWithValue(backend)],
    );
    addTearDown(container.dispose);
    expect(
      await container.read(maxVolumeProvider.future),
      const VolumeLimits(),
      reason: 'nothing stored: speaker 70, headphones 50, speaker in use',
    );
    final notifier = container.read(maxVolumeProvider.notifier);
    for (var i = 0; i < 6; i++) {
      notifier.change(VolumeOutput.headphones, -1);
    }
    notifier.change(VolumeOutput.speaker, 1);
    notifier.switchOutput();
    expect(
      notifier.current,
      const VolumeLimits(
        active: VolumeOutput.headphones,
        speaker: 80,
        headphones: 10,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(backend.volume, notifier.current);
    for (var i = 0; i < 5; i++) {
      notifier.change(VolumeOutput.speaker, 1);
    }
    notifier.switchOutput();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(backend.volume?.speaker, 100);
    expect(backend.volume?.active, VolumeOutput.speaker);
  });

  test('a value set some other way steps onto the tens', () async {
    final backend = FakeBackend(latency: Duration.zero)
      ..volume = const VolumeLimits(speaker: 73);
    final container = ProviderContainer(
      overrides: [playerBackendProvider.overrideWithValue(backend)],
    );
    addTearDown(container.dispose);
    await container.read(maxVolumeProvider.future);
    final notifier = container.read(maxVolumeProvider.notifier)
      ..change(VolumeOutput.speaker, 1);
    expect(notifier.current.speaker, 80);
  });
}
