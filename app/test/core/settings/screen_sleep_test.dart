import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/settings/screen_sleep.dart';

void main() {
  test('a stored value shows as the closest choice', () {
    expect(ScreenSleep.bySeconds(null), ScreenSleep.minutes2);
    expect(ScreenSleep.bySeconds(-3), ScreenSleep.minutes2);
    expect(ScreenSleep.bySeconds(0), ScreenSleep.never);
    expect(ScreenSleep.bySeconds(120), ScreenSleep.minutes2);
    expect(ScreenSleep.bySeconds(5), ScreenSleep.seconds30);
    expect(ScreenSleep.bySeconds(90), ScreenSleep.minute1, reason: 'a tie');
    expect(ScreenSleep.bySeconds(86400), ScreenSleep.minutes10);
  });

  test(
    'left/right stop at 30 sec and Never, and each choice is saved',
    () async {
      final backend = FakeBackend(latency: Duration.zero)
        ..screenSleepSeconds = 30;
      final container = ProviderContainer(
        overrides: [playerBackendProvider.overrideWithValue(backend)],
      );
      addTearDown(container.dispose);
      expect(
        await container.read(screenSleepProvider.future),
        ScreenSleep.seconds30,
      );
      final notifier = container.read(screenSleepProvider.notifier);
      notifier.cycle(-1);
      expect(notifier.current, ScreenSleep.seconds30);
      for (var i = 0; i < 10; i++) {
        notifier.cycle(1);
      }
      expect(notifier.current, ScreenSleep.never);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(backend.screenSleepSeconds, 0);
      notifier.cycle(-1);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(backend.screenSleepSeconds, 600);
    },
  );
}
