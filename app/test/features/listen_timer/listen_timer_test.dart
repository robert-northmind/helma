import 'package:flutter/services.dart';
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

Future<void> _enter(WidgetTester tester, String pin) async {
  for (final c in pin.split('')) {
    for (var i = 0; i < int.parse(c); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    }
    await _press(tester, LogicalKeyboardKey.enter);
  }
}

String _path(ProviderContainer c) =>
    c.read(appRouterProvider).routerDelegate.currentConfiguration.uri.path;

/// Parent mode → Timer, behind the PIN.
Future<void> _openTimer(WidgetTester tester, ProviderContainer c) async {
  c.read(appRouterProvider).go(Routes.parentMode);
  await tester.pumpAndSettle();
  await _enter(tester, '1234');
  expect(find.text('Timer'), findsOneWidget);
  await _press(tester, LogicalKeyboardKey.enter);
  expect(_path(c), Routes.timer);
}

/// Waits out the fake's latency for [call].
Future<T> _fake<T>(WidgetTester tester, Future<T> call) async {
  await tester.pump(const Duration(milliseconds: 50));
  return call;
}

/// Lets the fake's timer run out.
Future<void> _runOut(WidgetTester tester, FakeBackend b) async {
  await tester.pump(b.timerMinute * 60);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('start: length and mode, then the shelves and a countdown', (
    tester,
  ) async {
    final backend = FakeBackend()..parentPinValue = '1234';
    final container = await _start(tester, backend);
    container.read(appRouterProvider).go(Routes.parentMode);
    await tester.pumpAndSettle();
    await _enter(tester, '1234');
    expect(find.text('Off'), findsOneWidget, reason: 'no timer yet');
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('20 min'), findsOneWidget, reason: 'the last length');
    expect(find.text('Play a sound'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowRight); // 30
    await _press(tester, LogicalKeyboardKey.arrowRight); // 45
    await _press(tester, LogicalKeyboardKey.arrowLeft); // 30
    expect(find.text('30 min'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('Lock the GPi'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter); // Start

    expect(backend.timerChoice, (minutes: 30, mode: TimerMode.lock));
    expect(backend.timer.value.phase, TimerPhase.running);
    expect(_path(container), Routes.stories);
    expect(container.read(parentLockProvider), isNull, reason: 'left it');
    expect(find.text('30 min'), findsOneWidget, reason: 'the status bar');

    // Back in Timer: the time left, and Cancel.
    await _openTimer(tester, container);
    expect(find.text('Start again'), findsOneWidget);
    expect(find.text('30 min left'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown);
    }
    await _press(tester, LogicalKeyboardKey.enter); // Cancel timer
    expect(backend.timer.value.phase, TimerPhase.off);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('30 min'), findsOneWidget, reason: 'only the row');
  });

  testWidgets('alarm: time is up, any button goes back', (tester) async {
    final backend = FakeBackend()
      ..parentPinValue = '1234'
      ..timerMinute = const Duration(milliseconds: 10);
    final container = await _start(tester, backend);
    container.read(appRouterProvider).go(Routes.music);
    await tester.pumpAndSettle();
    await _fake(tester, backend.startTimer(minutes: 5, mode: TimerMode.alarm));
    await tester.pumpAndSettle();
    await _runOut(tester, backend);
    expect(_path(container), Routes.timeUp);
    expect(find.text("Time's up!"), findsOneWidget);
    expect(find.text('Press any button'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.space); // Start too
    expect(backend.timer.value.phase, TimerPhase.off);
    expect(_path(container), Routes.music);
  });

  testWidgets('lock: nothing but the PIN; then unlock or more time', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..parentPinValue = '1234'
      ..timerMinute = const Duration(seconds: 1);
    final container = await _start(tester, backend);
    await _fake(tester, backend.startTimer(minutes: 1, mode: TimerMode.lock));
    await _runOut(tester, backend);
    expect(_path(container), Routes.timeUp);
    expect(find.text('A grown-up can unlock it'), findsOneWidget);

    for (final k in [
      LogicalKeyboardKey.escape,
      LogicalKeyboardKey.home,
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.keyX,
    ]) {
      await _press(tester, k);
      expect(_path(container), Routes.timeUp);
    }
    container.read(appRouterProvider).go(Routes.music);
    await tester.pumpAndSettle();
    expect(_path(container), Routes.timeUp, reason: 'kept over everything');
    final library = await _fake(tester, backend.library());
    await _fake(tester, backend.play(library.items.first.id));
    expect(backend.state.value.playing, isFalse, reason: 'nothing plays');

    await _press(tester, LogicalKeyboardKey.enter); // Unlock
    expect(find.text('Enter the parent PIN'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape); // back to the face
    expect(find.text("Time's up!"), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    await _enter(tester, '1234');
    expect(find.text('10 more minutes'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter); // 10 more minutes
    expect(backend.timer.value.phase, TimerPhase.running);
    expect(backend.timer.value.mode, TimerMode.lock);
    expect(container.read(parentLockProvider), isNull);
    expect(_path(container), Routes.music, reason: 'where it went last');

    await _runOut(tester, backend);
    expect(_path(container), Routes.timeUp);
    await _press(tester, LogicalKeyboardKey.enter);
    await _enter(tester, '1234');
    await _press(tester, LogicalKeyboardKey.enter); // Unlock
    expect(backend.timer.value.phase, TimerPhase.off);
    expect(_path(container), Routes.music);
  });

  testWidgets('a wrong PIN on the lock screen keeps it locked', (tester) async {
    final backend = FakeBackend()..parentPinValue = '1234';
    final container = await _start(tester, backend);
    backend.timer.value = const ListenTimer(
      phase: TimerPhase.locked,
      mode: TimerMode.lock,
    );
    await tester.pumpAndSettle();
    expect(_path(container), Routes.timeUp);
    await _press(tester, LogicalKeyboardKey.enter);
    await _enter(tester, '1111');
    expect(find.text('Wrong PIN'), findsOneWidget);
    expect(_path(container), Routes.timeUp);
    expect(backend.timer.value.phase, TimerPhase.locked);
  });
}
