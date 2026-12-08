import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/app.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/router/app_router.dart';
import 'package:gpi_player/features/parent_mode/domain/parent_lock.dart';
import 'package:gpi_player/features/splash/domain/app_ready_provider.dart';

import '../../support/fonts.dart';

class _Sleepy extends FakeBackend {
  void sleep() => screenOn.value = false;
  void wake() => screenOn.value = true;
}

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

/// Up/down to each digit, A along.
Future<void> _enter(WidgetTester tester, String pin) async {
  for (final c in pin.split('')) {
    final d = int.parse(c);
    for (var i = 0; i < d; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    }
    await _press(tester, LogicalKeyboardKey.enter);
  }
}

String _path(ProviderContainer c) =>
    c.read(appRouterProvider).routerDelegate.currentConfiguration.uri.path;

void main() {
  testWidgets('first time: choose a PIN twice; a slip asks again', (
    tester,
  ) async {
    final backend = FakeBackend();
    final container = await _start(tester, backend);
    container.read(appRouterProvider).go(Routes.parentMode);
    await tester.pumpAndSettle();
    expect(find.text('Choose a parent PIN'), findsOneWidget);
    await _enter(tester, '2580');
    expect(find.text('Enter it again'), findsOneWidget);
    await _enter(tester, '2581');
    expect(find.text('Choose a parent PIN'), findsOneWidget);
    expect(find.text("The two didn't match. Choose again."), findsOneWidget);
    expect(backend.parentPinValue, isNull);
    await _enter(tester, '2580');
    await _enter(tester, '2580');
    expect(backend.parentPinValue, '2580');
    expect(find.text('Manage library'), findsOneWidget);
    expect(container.read(parentLockProvider), '2580');
  });

  testWidgets('only the selected digit shows', (tester) async {
    final container = await _start(tester, FakeBackend()..parentPinValue = '1');
    container.read(appRouterProvider).go(Routes.parentMode);
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.arrowUp);
    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(find.text('2'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('2'), findsNothing);
    expect(find.text('0'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowDown); // 0 → 9
    expect(find.text('9'), findsOneWidget);
  });

  testWidgets('locks on leaving, and when the screen sleeps', (tester) async {
    final backend = _Sleepy()..parentPinValue = '1234';
    final container = await _start(tester, backend);
    final router = container.read(appRouterProvider);

    // Its screens can't be opened around the PIN.
    router.go(Routes.manageLibrary);
    await tester.pumpAndSettle();
    expect(_path(container), Routes.parentMode);
    expect(find.text('Enter the parent PIN'), findsOneWidget);

    await _enter(tester, '1234');
    await _press(tester, LogicalKeyboardKey.arrowDown); // past Timer
    await _press(tester, LogicalKeyboardKey.enter); // Manage library
    expect(_path(container), Routes.manageLibrary);
    await _press(tester, LogicalKeyboardKey.escape);
    await _press(tester, LogicalKeyboardKey.escape); // Settings
    expect(container.read(parentLockProvider), isNull);
    await _press(tester, LogicalKeyboardKey.enter); // Theme: no-op path
    router.go(Routes.parentMode);
    await tester.pumpAndSettle();
    expect(find.text('Enter the parent PIN'), findsOneWidget);

    await _enter(tester, '1234');
    await _press(tester, LogicalKeyboardKey.arrowDown); // past Timer
    await _press(tester, LogicalKeyboardKey.enter); // Manage library
    backend.sleep();
    await tester.pumpAndSettle();
    expect(container.read(parentLockProvider), isNull);
    expect(_path(container), Routes.parentMode);
    backend.wake();
    await tester.pump(const Duration(milliseconds: 50)); // fake latency
    await tester.pumpAndSettle();
    expect(find.text('Enter the parent PIN'), findsOneWidget);
  });

  testWidgets('max volume: speaker and headphones, and which is in use', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..parentPinValue = '1234'
      ..volume = const VolumeLimits(speaker: 90);
    final container = await _start(tester, backend);
    container.read(appRouterProvider).go(Routes.maxVolume);
    await tester.pumpAndSettle();
    expect(_path(container), Routes.parentMode, reason: 'behind the PIN');
    await _enter(tester, '1234');
    for (var i = 0; i < 5; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(find.textContaining('Speaker · 90 %'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(_path(container), Routes.maxVolume);
    expect(find.text('In use'), findsOneWidget);

    await _press(tester, LogicalKeyboardKey.arrowRight); // headphones
    expect(backend.volume?.active, VolumeOutput.headphones);
    await _press(tester, LogicalKeyboardKey.arrowDown); // Speaker
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.arrowRight); // stops at 100 %
    expect(find.textContaining('100 %'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowDown); // Headphones
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(find.textContaining('40 %'), findsOneWidget);
    expect(
      backend.volume,
      const VolumeLimits(
        active: VolumeOutput.headphones,
        speaker: 100,
        headphones: 40,
      ),
    );
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.textContaining('Headphones · 40 %'), findsOneWidget);
  });

  testWidgets('max volume: a Bluetooth max, which applies while one plays', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..parentPinValue = '1234'
      ..bluetoothConnectTime = const Duration(milliseconds: 100);
    final container = await _start(tester, backend);
    container.read(parentLockProvider.notifier).unlock('1234');
    container.read(appRouterProvider).go(Routes.maxVolume);
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown); // Bluetooth
    }
    expect(find.text('Bluetooth'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(find.textContaining('40 %'), findsOneWidget);
    expect(backend.volume?.bluetooth, 40);
    expect(find.byKey(const ValueKey('settings-footer')), findsNothing);

    // Headphones connect over Bluetooth: their max applies, and says so.
    unawaited(backend.connectBluetooth('kids'));
    await tester.pump(const Duration(milliseconds: 50)); // fake latency
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(
      find.text('A Bluetooth device is playing, so the Bluetooth max applies.'),
      findsOneWidget,
    );
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.textContaining('Bluetooth · 40 %'), findsOneWidget);

    unawaited(backend.disconnectBluetooth('kids'));
    await tester.pump(const Duration(milliseconds: 50)); // fake latency
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.textContaining('Speaker · 70 %'), findsOneWidget);
  });

  testWidgets("the Bluetooth row says what plays; A opens it", (tester) async {
    final backend = FakeBackend()
      ..parentPinValue = '1234'
      ..bluetoothConnectTime = const Duration(milliseconds: 100);
    final container = await _start(tester, backend);
    container.read(parentLockProvider.notifier).unlock('1234');
    container.read(appRouterProvider).go(Routes.parentMode);
    await tester.pumpAndSettle();
    expect(find.text('Not connected'), findsOneWidget);
    unawaited(backend.connectBluetooth('kitchen'));
    await tester.pump(const Duration(milliseconds: 50)); // fake latency
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('Kitchen speaker'), findsOneWidget);
    unawaited(backend.setBluetoothEnabled(false));
    await tester.pump(const Duration(milliseconds: 50)); // fake latency
    await tester.pumpAndSettle();
    expect(find.text('Kitchen speaker'), findsNothing);
    expect(find.text('Off'), findsNWidgets(2)); // and Timer's

    for (var i = 0; i < 4; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown); // Bluetooth
    }
    await _press(tester, LogicalKeyboardKey.enter);
    expect(_path(container), Routes.bluetooth);
    expect(find.text('Bluetooth is off'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('B steps back a digit, and from the first one leaves', (
    tester,
  ) async {
    final backend = FakeBackend()..parentPinValue = '1234';
    final container = await _start(tester, backend);
    container.read(appRouterProvider).go(Routes.parentMode);
    await tester.pumpAndSettle();
    // 1, then a slip on the second digit: back to the first, which shows
    // what was put there.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.arrowUp);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(_path(container), Routes.parentMode);
    expect(find.text('1'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(_path(container), Routes.settings);
  });

  testWidgets('change PIN', (tester) async {
    final backend = FakeBackend()..parentPinValue = '1234';
    final container = await _start(tester, backend);
    container.read(appRouterProvider).go(Routes.parentMode);
    await tester.pumpAndSettle();
    await _enter(tester, '1234');
    for (var i = 0; i < 8; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown);
    }
    await _press(tester, LogicalKeyboardKey.enter); // Change PIN
    expect(find.text('Choose a new PIN'), findsOneWidget);
    await _enter(tester, '4321');
    await _enter(tester, '4321');
    expect(backend.parentPinValue, '4321');
    expect(_path(container), Routes.parentMode);
    expect(find.text('Change PIN'), findsOneWidget);
    expect(container.read(parentLockProvider), '4321');
  });

  testWidgets('wrong PINs wait, and the wait counts down', (tester) async {
    final backend = FakeBackend()..parentPinValue = '1234';
    final container = await _start(tester, backend);
    container.read(appRouterProvider).go(Routes.parentMode);
    await tester.pumpAndSettle();
    await _enter(tester, '0000');
    expect(find.text('Wrong PIN'), findsOneWidget);
    await _enter(tester, '0000');
    await _enter(tester, '0000');
    expect(find.text('Too many tries. Wait 30 s.'), findsOneWidget);
    await _enter(tester, '1234'); // ignored while waiting
    expect(container.read(parentLockProvider), isNull);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Too many tries. Wait 28 s.'), findsOneWidget);
    backend.parentPinWaitOver();
    await tester.pump(const Duration(seconds: 30));
    await _enter(tester, '1234');
    expect(container.read(parentLockProvider), '1234');
  });
}
