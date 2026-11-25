import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/features/device_info/presentation/device_info_screen.dart';
import 'package:gpi_player/features/device_info/presentation/device_info_view_model.dart';
import 'package:gpi_player/l10n/app_localizations_en.dart';
import 'package:gpi_player/l10n/app_localizations_de.dart';

class _CountingBackend extends FakeBackend {
  _CountingBackend() : super(latency: Duration.zero);
  var reads = 0;
  var fail = false;

  @override
  Future<DeviceInfo> deviceInfo() async {
    reads++;
    if (fail) throw StateError('no service');
    return super.deviceInfo();
  }
}

void main() {
  final en = AppLocalizationsEn();

  test('values are formatted, and trouble is marked', () {
    String value(List<DeviceFact> f, String label) =>
        f.firstWhere((r) => r.label == label).value;
    bool warn(List<DeviceFact> f, String label) =>
        f.firstWhere((r) => r.label == label).warn;

    final fine = deviceFacts(FakeBackend().device, const [], en, 'en');
    expect(value(fine, en.freeSpace), '50.1 GB of 53.5 GB');
    expect(value(fine, en.freeMemory), '156 MB of 435 MB');
    expect(value(fine, en.temperature), '43.5 °C');
    expect(value(fine, en.runningFor), '3 h 9 min');
    expect(value(fine, en.version), '0.1.0 (42)');
    expect(
      value(
        deviceFacts(const DeviceInfo(version: '1.2.0+7-dirty'), null, en, 'en'),
        en.version,
      ),
      '1.2.0 (7, dirty)',
    );
    expect(value(fine, en.library), '0 stories · 0 albums');
    expect(fine.any((r) => r.warn), isFalse);

    const trouble = DeviceInfo(
      storageFree: 512000000,
      storageTotal: 15500000000,
      temperature: 81.2,
      power: PowerState.wasLow,
      uptime: Duration(days: 2, hours: 4),
      version: 'dev',
    );
    final bad = deviceFacts(trouble, null, en, 'en');
    expect(warn(bad, en.freeSpace), isTrue);
    expect(warn(bad, en.temperature), isTrue);
    expect(warn(bad, en.power), isTrue);
    expect(value(bad, en.power), en.powerWasLow);
    expect(value(bad, en.freeMemory), '–');
    expect(value(bad, en.library), '–');
    expect(value(bad, en.wifi), '–', reason: 'unknown');
    expect(
      value(
        deviceFacts(const DeviceInfo(wifiConnected: false), null, en, 'en'),
        en.wifi,
      ),
      en.notConnected,
    );
    expect(value(bad, en.runningFor), '2 d 4 h');
    expect(value(bad, en.version), 'dev');

    final de = deviceFacts(trouble, null, AppLocalizationsDe(), 'de');
    expect(de.first.value, '512 MB von 15,5 GB');
  });

  test('reads at once, every few seconds while on, and on waking', () async {
    final backend = _CountingBackend();
    final container = ProviderContainer(
      overrides: [
        playerBackendProvider.overrideWithValue(backend),
        deviceInfoRefreshProvider.overrideWithValue(
          const Duration(milliseconds: 20),
        ),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(deviceInfoViewModelProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);
    expect(container.read(deviceInfoViewModelProvider).info, backend.device);
    await Future<void>.delayed(const Duration(milliseconds: 70));
    expect(backend.reads, greaterThanOrEqualTo(3));

    backend.screenOn.value = false;
    await Future<void>.delayed(Duration.zero);
    final asleep = backend.reads;
    await Future<void>.delayed(const Duration(milliseconds: 70));
    expect(backend.reads, asleep, reason: 'not while the screen sleeps');
    backend.screenOn.value = true;
    await Future<void>.delayed(Duration.zero);
    expect(backend.reads, asleep + 1, reason: 'at once on waking');

    // A failed read keeps the last answer on screen.
    backend.fail = true;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final state = container.read(deviceInfoViewModelProvider);
    expect((state.info, state.failed), (backend.device, true));
    sub.close();
  });

  test('a library reload keeps the numbers on screen', () async {
    final backend = FakeBackend(latency: Duration.zero);
    final container = ProviderContainer(
      overrides: [playerBackendProvider.overrideWithValue(backend)],
    );
    addTearDown(container.dispose);
    final sub = container.listen(deviceInfoViewModelProvider, (_, _) {});
    addTearDown(sub.close);
    await container.read(libraryProvider.future);
    await Future<void>.delayed(Duration.zero);
    final before = container.read(deviceInfoViewModelProvider).info;
    expect(before, isNotNull);
    container.invalidate(libraryProvider);
    await container.read(libraryProvider.future);
    expect(container.read(deviceInfoViewModelProvider).info, before);
  });
}
