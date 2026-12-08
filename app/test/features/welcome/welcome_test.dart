import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/app.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/router/app_router.dart';
import 'package:gpi_player/features/splash/domain/app_ready_provider.dart';

import '../../support/fonts.dart';

Future<ProviderContainer> _start(WidgetTester tester, FakeBackend b) async {
  tester.view.physicalSize = const Size(640, 480);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await loadRealFonts();
  addTearDown(b.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        playerBackendProvider.overrideWithValue(b),
        splashMinTimeProvider.overrideWithValue(Duration.zero),
        screenTransitionProvider.overrideWithValue(Duration.zero),
      ],
      child: const GpiApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(GpiApp)));
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyEvent(k);
  await tester.pump(const Duration(milliseconds: 50)); // fake latency
  await tester.pumpAndSettle();
}

String _path(ProviderContainer c) =>
    c.read(appRouterProvider).routerDelegate.currentConfiguration.uri.path;

void main() {
  testWidgets('a device that is set up starts on the home screen', (
    tester,
  ) async {
    final container = await _start(tester, FakeBackend());
    expect(_path(container), Routes.home);
    container.read(appRouterProvider).go(Routes.welcome);
    await tester.pumpAndSettle();
    expect(_path(container), Routes.home);
  });

  testWidgets('a fresh device: language, look, PIN, Wi-Fi, time zone', (
    tester,
  ) async {
    final backend = FakeBackend()..setupIsDone = false;
    final container = await _start(tester, backend);
    expect(_path(container), Routes.welcome);
    expect(find.text('Choose your language'), findsOneWidget);

    // Nothing leads out of it: Start, Home, X.
    for (final key in [
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.home,
      LogicalKeyboardKey.keyX,
    ]) {
      await _press(tester, key);
      expect(_path(container), Routes.welcome);
    }
    container.read(appRouterProvider).go(Routes.settings);
    await tester.pumpAndSettle();
    expect(_path(container), Routes.welcome);

    // The language applies at once.
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(find.text('Wähle deine Sprache'), findsOneWidget);
    expect(backend.languageCode, 'de');
    await _press(tester, LogicalKeyboardKey.arrowUp);
    await _press(tester, LogicalKeyboardKey.arrowUp);
    await _press(tester, LogicalKeyboardKey.enter);

    // The look too; B goes a step back.
    expect(find.text('Pocket'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('Picture book'), findsOneWidget);
    expect(backend.themeName, 'book');
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Choose your language'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.enter);

    // The PIN, twice.
    expect(find.text('Choose a parent PIN'), findsOneWidget);
    for (var i = 0; i < 8; i++) {
      await _press(tester, LogicalKeyboardKey.enter);
    }
    expect(backend.parentPinValue, '0000');

    // Wi-Fi: connected already here, so Next is picked; the row under it
    // opens the list.
    expect(find.text('Connected to Home'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(_path(container), Routes.welcomeWifi);
    expect(find.text('Saved networks'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.home); // not out of the setup
    expect(_path(container), Routes.welcome);
    await _press(tester, LogicalKeyboardKey.arrowUp); // Next
    await _press(tester, LogicalKeyboardKey.enter);

    // The time zone starts on the guess; the clock follows the pick.
    expect(find.text('Pick a city that has your time.'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowDown); // Stockholm
    await _press(tester, LogicalKeyboardKey.arrowDown); // Helsinki
    await _press(tester, LogicalKeyboardKey.enter);
    expect(backend.timeZoneId, 'Europe/Helsinki');
    expect(backend.status.value.utcOffset, 120);

    expect(find.text('All set!'), findsOneWidget);
    expect(backend.setupIsDone, isFalse);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(backend.setupIsDone, isTrue);
    expect(_path(container), Routes.home);
  });

  testWidgets('cut short after the PIN: the setup comes back without it', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..setupIsDone = false
      ..parentPinValue = '2580';
    await _start(tester, backend);
    await _press(tester, LogicalKeyboardKey.enter); // language
    await _press(tester, LogicalKeyboardKey.enter); // look
    expect(find.text('Connected to Home'), findsOneWidget);
  });

  testWidgets('Wi-Fi can be left for later', (tester) async {
    final backend = FakeBackend()
      ..setupIsDone = false
      ..parentPinValue = '2580';
    await _start(tester, backend);
    unawaited(backend.setWifiEnabled(false));
    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Choose a network'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowDown); // Skip for now
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Pick a city that has your time.'), findsOneWidget);
  });

  testWidgets('joining from the list comes back to the setup by itself', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..setupIsDone = false
      ..parentPinValue = '2580'
      ..wifiConnectTime = const Duration(milliseconds: 300);
    final container = await _start(tester, backend);
    await _press(tester, LogicalKeyboardKey.enter); // language
    await _press(tester, LogicalKeyboardKey.enter); // look
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter); // another network
    expect(_path(container), Routes.welcomeWifi);
    await _press(tester, LogicalKeyboardKey.arrowDown); // Home
    await _press(tester, LogicalKeyboardKey.arrowDown); // Grandma
    await _press(tester, LogicalKeyboardKey.arrowDown); // Cabin
    await _press(tester, LogicalKeyboardKey.arrowDown); // Café Lumen, open
    await _press(tester, LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(_path(container), Routes.welcome);
    expect(find.text('Connected to Café Lumen'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter); // Next
    expect(find.text('Pick a city that has your time.'), findsOneWidget);
  });

  testWidgets('a held button goes on through the cities', (tester) async {
    final backend = FakeBackend()
      ..setupIsDone = false
      ..parentPinValue = '2580';
    await _start(tester, backend);
    await _press(tester, LogicalKeyboardKey.enter); // language
    await _press(tester, LogicalKeyboardKey.enter); // look
    await _press(tester, LogicalKeyboardKey.enter); // Wi-Fi
    // Berlin; down held for the wait and three more steps.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(milliseconds: 350 + 3 * 150 + 20));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(seconds: 1)); // no more
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.enter);
    expect(backend.timeZoneId, 'Asia/Tokyo');
  });

  testWidgets('Parent mode changes the time zone', (tester) async {
    final backend = FakeBackend()..parentPinValue = '0000';
    final container = await _start(tester, backend);
    container.read(appRouterProvider).go(Routes.parentMode);
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await _press(tester, LogicalKeyboardKey.enter);
    }
    container.read(appRouterProvider).go(Routes.timeZone);
    await tester.pumpAndSettle();
    // Berlin is the third of seven: a screenful west goes round the end.
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(backend.timeZoneId, 'Europe/Helsinki');
    expect(_path(container), Routes.parentMode);
  });
}
