import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/app.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/router/app_router.dart';
import 'package:gpi_player/features/parent_mode/domain/parent_lock.dart';
import 'package:gpi_player/features/parent_mode/presentation/pin_pad.dart';
import 'package:gpi_player/features/splash/domain/app_ready_provider.dart';
import 'package:gpi_player/features/update/presentation/update_art.dart';
import 'package:gpi_player/features/update/presentation/update_screen.dart';

import '../../support/fonts.dart';

/// A check takes 200 ms, the download 10 × 50 ms, and each of the nine
/// things the updater says while it installs 200 ms.
FakeBackend _fake() => FakeBackend()
  ..parentPinValue = '1234'
  ..updateCheckTime = const Duration(milliseconds: 200)
  ..updateDownloadStep = const Duration(milliseconds: 50)
  ..updateInstallStep = const Duration(milliseconds: 200);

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
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(GpiApp)));
}

/// Opens Parent mode → Software update (unlocked); the check has started.
Future<ProviderContainer> _open(WidgetTester tester, FakeBackend b) async {
  final container = await _start(tester, b);
  container.read(parentLockProvider.notifier).unlock('1234');
  container.read(appRouterProvider).go(Routes.update);
  await tester.pump(const Duration(milliseconds: 50)); // the screen
  await tester.pump(const Duration(milliseconds: 50)); // the fake's answer
  await tester.pump(const Duration(milliseconds: 50)); // the check began
  return container;
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyEvent(k);
  await tester.pump(const Duration(milliseconds: 80)); // fake latency, twice
  await tester.pump(const Duration(milliseconds: 20));
}

Future<void> _wait(WidgetTester tester, int ms) async {
  await tester.pump(Duration(milliseconds: ms));
  await tester.pump(const Duration(milliseconds: 80));
  await tester.pump(const Duration(milliseconds: 20));
}

/// Lets the fake go on until [there], and the screen show it.
Future<void> _until(WidgetTester tester, bool Function() there) async {
  for (var i = 0; i < 300 && !there(); i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(there(), isTrue);
  await tester.pump(const Duration(milliseconds: 45));
  await tester.pump(const Duration(milliseconds: 5));
}

String _headline(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('update-headline'))).data!;

String _step(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('update-step'))).data!;

String _result(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('update-result'))).data!;

double? _bar(WidgetTester tester) => tester
    .widget<LinearProgressIndicator>(
      find.byKey(const ValueKey('update-install-progress')),
    )
    .value;

String _path(ProviderContainer c) =>
    c.read(appRouterProvider).routerDelegate.currentConfiguration.uri.path;

/// Leaves the screen and lets the fake's last answers arrive.
Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('looks when it opens, asks, installs, and says how it went', (
    tester,
  ) async {
    final b = _fake();
    final c = await _open(tester, b);
    expect(_headline(tester), 'Looking for a new version…');
    expect(find.text('Installed version: 0.1.0 (77)'), findsOneWidget);

    await _wait(tester, 200);
    expect(_headline(tester), 'Version 0.2.0 (124) is available.');
    expect(find.text('Download: 187 MB'), findsOneWidget);
    expect(find.textContaining('New learning games'), findsOneWidget);
    expect(find.text('Install'), findsOneWidget);

    // A asks first; B keeps the old version and stays here.
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Install version 0.2.0 (124)?'), findsOneWidget);
    expect(b.updateInfo.phase, UpdatePhase.available);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Install version 0.2.0 (124)?'), findsNothing);
    expect(_path(c), Routes.update);

    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(b.updateInfo.phase, UpdatePhase.downloading);
    expect(_headline(tester), startsWith('Downloading…'));
    expect(find.byKey(const ValueKey('update-progress')), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    await _wait(tester, 500); // downloaded: the updater has it
    expect(b.updateInfo.phase, UpdatePhase.verifying);
    // The install's own screen, naming the version being installed and
    // never the one that still runs.
    expect(_path(c), Routes.updating);
    expect(find.byType(UpdateArt), findsOneWidget);
    expect(_step(tester), 'Checking version 0.2.0 (124)…');
    expect(find.textContaining('0.1.0'), findsNothing);
    expect(_bar(tester), 0);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('update-time'))).data,
      "About 3 minutes left. Don't switch Helma off.",
    );
    // No way out now: it ends with a restart.
    expect(find.text('Back'), findsNothing);
    expect(find.text('Cancel'), findsNothing);
    expect(find.text('OK'), findsNothing);
    for (final key in [
      LogicalKeyboardKey.escape,
      LogicalKeyboardKey.home,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.keyX,
      LogicalKeyboardKey.space,
    ]) {
      await _press(tester, key);
      expect(_path(c), Routes.updating);
    }

    // One bar across the steps.
    await _until(tester, () => b.updateInfo.progress == 0.3);
    expect(_step(tester), 'Installing version 0.2.0 (124)…');
    expect(_bar(tester), 0.3);
    await _until(tester, () => b.updateInfo.step == UpdateStep.restart);
    expect(_step(tester), 'Restarting with version 0.2.0 (124)…');
    await _until(tester, () => b.updateInfo.progress == 0.9);
    expect(_step(tester), 'Checking that version 0.2.0 (124) works…');
    expect(_bar(tester), 0.9);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('update-time'))).data,
      "Almost done. Don't switch Helma off.",
    );

    await _until(tester, () => b.updateInfo.notice != null);
    expect(_result(tester), 'Helma now has version 0.2.0 (124).');
    // It stays until a parent has seen it, however long that takes.
    await tester.pump(const Duration(minutes: 5));
    expect(_result(tester), 'Helma now has version 0.2.0 (124).');
    expect(b.updateInfo.notice, isNotNull);
    for (final key in [LogicalKeyboardKey.escape, LogicalKeyboardKey.home]) {
      await _press(tester, key);
      expect(b.updateInfo.notice, isNotNull);
      expect(_path(c), Routes.updating);
    }

    // OK: seen. Parent mode locked on the way, so: the shelves.
    await _press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(b.updateInfo.notice, isNull);
    expect(_path(c), Routes.home);
    await _end(tester);
  });

  testWidgets('B stops a download; leaving the screen does too', (
    tester,
  ) async {
    final b = _fake();
    final c = await _open(tester, b);
    await _wait(tester, 200);
    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.enter);
    await _wait(tester, 100);
    expect(b.updateInfo.phase, UpdatePhase.downloading);

    await _press(tester, LogicalKeyboardKey.escape);
    expect(b.updateInfo.phase, UpdatePhase.available);
    expect(_path(c), Routes.update);
    expect(_headline(tester), 'Version 0.2.0 (124) is available.');

    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(b.updateInfo.phase, UpdatePhase.downloading);
    await _press(tester, LogicalKeyboardKey.home); // off to the shelves
    await tester.pumpAndSettle();
    expect(_path(c), isNot(Routes.update));
    expect(b.updateInfo.phase, UpdatePhase.available);
    await tester.pump(const Duration(seconds: 2));
    expect(b.updateInfo.phase, UpdatePhase.available); // nothing installed
    await _end(tester);
  });

  testWidgets('a release that did not start: back on the old version', (
    tester,
  ) async {
    final b = _fake()..updateOutcome = UpdateResult.rolledBack;
    final c = await _open(tester, b);
    await _wait(tester, 200);
    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.enter);
    await _until(tester, () => b.updateInfo.step == UpdateStep.rollback);
    // The old version is put back: said so, with no bar and no promise.
    expect(b.updateInfo.step, UpdateStep.rollback);
    expect(_step(tester), startsWith("Version 0.2.0 (124) didn't start."));
    expect(find.byKey(const ValueKey('update-install-progress')), findsNothing);
    await _until(tester, () => b.updateInfo.notice != null);
    expect(
      _result(tester),
      "Version 0.2.0 (124) didn't start properly. "
      'Helma runs the version from before.',
    );
    expect(b.updateInfo.version, '0.1.0+77');
    await tester.pump(const Duration(minutes: 5));
    expect(b.updateInfo.notice, isNotNull); // still there
    await _press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(b.updateInfo.notice, isNull);
    expect(_path(c), Routes.home);
    await _end(tester);
  });

  testWidgets('a refused release says why', (tester) async {
    final b = _fake()..updateOutcome = UpdateResult.failed;
    await _open(tester, b);
    await _wait(tester, 200);
    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.enter);
    await _until(tester, () => b.updateInfo.notice != null);
    expect(_result(tester), "The update wasn't installed.");
    expect(find.textContaining("isn't signed with a key"), findsOneWidget);
    await _end(tester);
  });

  testWidgets('no internet: says so, A tries again', (tester) async {
    final b = _fake()..updateCheckError = UpdateError.offline;
    await _open(tester, b);
    await _wait(tester, 200);
    expect(
      _headline(tester),
      'No internet. Connect Helma to Wi-Fi and try again.',
    );
    b.updateCheckError = null;
    await _press(tester, LogicalKeyboardKey.enter);
    expect(_headline(tester), 'Looking for a new version…');
    await _wait(tester, 200);
    expect(_headline(tester), 'Version 0.2.0 (124) is available.');
    await _end(tester);
  });

  testWidgets('a release that needs a setup first is not installed', (
    tester,
  ) async {
    final b = _fake()..updateNeedsSetup = true;
    await _open(tester, b);
    await _wait(tester, 200);
    expect(_headline(tester), startsWith("Version 0.2.0 (124) can't be"));
    expect(find.text('Install'), findsNothing);
    await _press(tester, LogicalKeyboardKey.enter); // looks again
    expect(b.updateInfo.phase, UpdatePhase.checking);
    await _end(tester);
  });

  testWidgets('up to date: A looks again', (tester) async {
    final b = _fake()..updateFound = null;
    await _open(tester, b);
    await _wait(tester, 200);
    expect(_headline(tester), 'Helma is up to date.');
    await _press(tester, LogicalKeyboardKey.enter);
    expect(b.updateInfo.phase, UpdatePhase.checking);
    await _end(tester);
  });

  testWidgets('only behind the parent PIN', (tester) async {
    final b = _fake();
    final c = await _start(tester, b);
    c.read(appRouterProvider).go(Routes.update);
    await tester.pumpAndSettle();
    expect(_path(c), Routes.parentMode);
    expect(find.byType(PinPad), findsOneWidget);
    expect(find.byType(UpdateScreen), findsNothing);
    expect(b.updateInfo.phase, UpdatePhase.idle); // nothing looked for
    await _end(tester);
  });

  testWidgets('after the restart the new UI carries on: checking, then how '
      'it went, until A', (tester) async {
    const found = AvailableUpdate(version: '0.2.0+124', size: 1);
    final b = _fake()
      ..updateInfo = const UpdateInfo(
        phase: UpdatePhase.restarting,
        version: '0.1.0+77',
        available: found,
        step: UpdateStep.check,
        progress: 0.8,
      );
    final c = await _start(tester, b);
    await tester.pump(const Duration(milliseconds: 100));
    expect(_path(c), Routes.updating);
    expect(_step(tester), 'Checking that version 0.2.0 (124) works…');
    expect(_bar(tester), 0.8);

    b.tellUpdate(
      const UpdateInfo(
        version: '0.2.0+124',
        notice: UpdateNotice(result: UpdateResult.done, version: '0.2.0+124'),
      ),
    );
    await _wait(tester, 100);
    expect(_result(tester), 'Helma now has version 0.2.0 (124).');
    await tester.pump(const Duration(minutes: 5));
    expect(b.updateInfo.notice, isNotNull);
    await _press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(b.updateInfo.notice, isNull);
    expect(_path(c), Routes.home);
    await _end(tester);
  });

  testWidgets('an updater that does not say how far it is: no bar', (
    tester,
  ) async {
    final b = _fake()
      ..updateInfo = const UpdateInfo(
        phase: UpdatePhase.installing,
        version: '0.1.0+77',
        available: AvailableUpdate(version: '0.2.0+124', size: 1),
      );
    final c = await _start(tester, b);
    await tester.pump(const Duration(milliseconds: 100));
    expect(_path(c), Routes.updating);
    expect(_step(tester), 'Installing version 0.2.0 (124)…');
    expect(find.byKey(const ValueKey('update-install-progress')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('update-time'))).data,
      "This takes about 3 minutes. Don't switch Helma off.",
    );
    // The wall builds by itself.
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
    await _end(tester);
  });

  testWidgets('a result that comes while the app runs covers the screen '
      'and gives it back', (tester) async {
    final b = _fake();
    final c = await _start(tester, b);
    c.read(appRouterProvider).go(Routes.settings);
    await tester.pumpAndSettle();
    // The boot's check of an update the power went out in ended.
    b.tellUpdate(
      const UpdateInfo(
        version: '0.1.0+77',
        notice: UpdateNotice(
          result: UpdateResult.rolledBack,
          version: '0.2.0+124',
          error: UpdateError.unhealthy,
        ),
      ),
    );
    await _wait(tester, 100);
    expect(_path(c), Routes.updating);
    expect(_result(tester), contains("didn't start properly"));
    await _press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(b.updateInfo.notice, isNull);
    expect(_path(c), Routes.settings);
    await _end(tester);
  });
}
