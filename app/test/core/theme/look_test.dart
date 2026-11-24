import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/app.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/router/app_router.dart';
import 'package:gpi_player/core/theme/app_theme.dart';
import 'package:gpi_player/features/settings/presentation/settings_screen.dart';
import 'package:gpi_player/features/splash/domain/app_ready_provider.dart';

class _Broken extends FakeBackend {
  _Broken() : super(latency: Duration.zero);

  @override
  Future<String?> theme() async => throw StateError('no service');
}

class _CountingWrites extends FakeBackend {
  _CountingWrites() : super(latency: const Duration(milliseconds: 20));
  final written = <String>[];

  @override
  Future<void> setTheme(String name) async {
    written.add(name);
    await super.setTheme(name);
  }
}

ProviderContainer _container(FakeBackend backend) {
  addTearDown(backend.dispose);
  final c = ProviderContainer(
    overrides: [playerBackendProvider.overrideWithValue(backend)],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test(
    'the stored look is loaded; unknown, missing or failing → fallback',
    () async {
      for (final (stored, expected) in [
        ('cassette', Look.cassette),
        ('book', Look.pictureBook),
        ('neon', Look.fallback),
        (null, Look.fallback),
      ]) {
        final backend = FakeBackend(latency: Duration.zero)..themeName = stored;
        expect(await _container(backend).read(lookProvider.future), expected);
      }
      expect(
        await _container(_Broken()).read(lookProvider.future),
        Look.fallback,
      );
    },
  );

  test('cycling wraps both ways and saves', () async {
    final backend = FakeBackend(latency: Duration.zero);
    final c = _container(backend);
    await c.read(lookProvider.future);
    final looks = c.read(lookProvider.notifier);

    looks.cycle(-1);
    expect(c.read(lookProvider).value, Look.cassette);
    looks.cycle(1);
    expect(c.read(lookProvider).value, Look.pocket);
    looks.cycle(1);
    await pumpEventQueue();
    expect(backend.themeName, 'book');
  });

  test(
    'quick presses store the last look shown, one write at a time',
    () async {
      final backend = _CountingWrites();
      final c = _container(backend);
      await c.read(lookProvider.future);
      final looks = c.read(lookProvider.notifier);
      looks.cycle(1); // book: written now
      looks.cycle(1); // cassette
      looks.cycle(1); // pocket: the latest, written after the first
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(backend.written, ['book', 'pocket']);
      expect(backend.themeName, 'pocket');
    },
  );

  testWidgets('Settings → Theme switches every screen and saves', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final backend = FakeBackend();
    addTearDown(backend.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          playerBackendProvider.overrideWithValue(backend),
          splashMinTimeProvider.overrideWithValue(Duration.zero),
          screenTransitionProvider.overrideWithValue(Duration.zero),
        ],
        child: const GpiApp(),
      ),
    );
    await tester.pumpAndSettle();
    Look shown() => HelmaStyle.of(find.byType(Scaffold).evaluate().last).look;
    Future<void> press(LogicalKeyboardKey k) async {
      await tester.sendKeyEvent(k);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
    }

    expect(shown(), Look.pocket);
    await press(LogicalKeyboardKey.arrowLeft); // Stories → Settings (wraps)
    await press(LogicalKeyboardKey.enter);
    await press(LogicalKeyboardKey.arrowDown); // Theme
    expect(find.text('Pocket'), findsOneWidget);

    await press(LogicalKeyboardKey.arrowRight);
    expect(shown(), Look.pictureBook);
    expect(find.text('Picture book'), findsOneWidget);
    expect(backend.themeName, 'book');

    // The screen on top keeps the keyboard while the look changes.
    bool settingsHasFocus() {
      var found = false;
      FocusManager.instance.primaryFocus!.context!.visitAncestorElements((e) {
        found = e.widget is SettingsScreen;
        return !found;
      });
      return found;
    }

    expect(settingsHasFocus(), isTrue);
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.arrowLeft);
    expect(shown(), Look.cassette);
    expect(backend.themeName, 'cassette');

    await press(LogicalKeyboardKey.escape); // home, in the new look
    expect(shown(), Look.cassette);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
