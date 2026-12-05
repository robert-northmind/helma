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
import 'package:gpi_player/features/parent_mode/presentation/pin_pad.dart';
import 'package:gpi_player/features/splash/domain/app_ready_provider.dart';
import 'package:gpi_player/features/update/presentation/update_notice.dart';
import 'package:gpi_player/features/update/presentation/update_screen.dart';

import '../../support/fonts.dart';

/// A check takes 200 ms, the download 10 × 50 ms, and each of the three
/// install steps 200 ms.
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

String _headline(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('update-headline'))).data!;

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
    expect(_headline(tester), 'Installing…');
    expect(find.text("Don't switch Helma off."), findsOneWidget);
    // No way out now: it ends with a restart.
    expect(find.text('Back'), findsNothing);
    expect(find.text('Cancel'), findsNothing);
    for (final key in [
      LogicalKeyboardKey.escape,
      LogicalKeyboardKey.home,
      LogicalKeyboardKey.enter,
    ]) {
      await _press(tester, key);
      expect(_path(c), Routes.update);
    }

    await _wait(tester, 700);
    expect(_headline(tester), 'Helma now has version 0.2.0 (124).');
    expect(find.text('Installed version: 0.2.0 (124)'), findsOneWidget);
    expect(find.byType(UpdateNoticeBox), findsOneWidget);
    expect(find.byKey(const ValueKey('update-notice')), findsNothing);

    // OK: seen, and it looks again.
    await _press(tester, LogicalKeyboardKey.enter);
    expect(b.updateInfo.notice, isNull);
    await _wait(tester, 300);
    expect(_headline(tester), 'Helma is up to date.');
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
    await _wait(tester, 1300);
    expect(
      _headline(tester),
      "Version 0.2.0 (124) didn't start properly. "
      'Helma runs the version from before.',
    );
    expect(find.text('Installed version: 0.1.0 (77)'), findsOneWidget);
    // Leaving counts as seen.
    await _press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_path(c), Routes.parentMode);
    expect(b.updateInfo.notice, isNull);
    await _end(tester);
  });

  testWidgets('a refused release says why', (tester) async {
    final b = _fake()..updateOutcome = UpdateResult.failed;
    await _open(tester, b);
    await _wait(tester, 200);
    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.enter);
    await _wait(tester, 800);
    expect(_headline(tester), "The update wasn't installed.");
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

  testWidgets('after the restart, any screen says how the install went', (
    tester,
  ) async {
    final b = _fake()
      ..updateInfo = const UpdateInfo(
        version: '0.2.0+124',
        notice: UpdateNotice(result: UpdateResult.done, version: '0.2.0+124'),
      );
    await _start(tester, b);
    expect(find.byKey(const ValueKey('update-notice')), findsOneWidget);
    expect(find.text('Helma now has version 0.2.0 (124).'), findsOneWidget);
    await tester.pump(UpdateNoticeNotifier.shownFor);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('update-notice')), findsNothing);
    expect(b.updateInfo.notice, isNull); // seen
    await _end(tester);
  });

  testWidgets('the notice also comes while the app runs', (tester) async {
    final b = _fake();
    await _start(tester, b);
    expect(find.byKey(const ValueKey('update-notice')), findsNothing);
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
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining("didn't start properly"), findsOneWidget);
    await tester.pump(UpdateNoticeNotifier.shownFor);
    await tester.pump(const Duration(milliseconds: 100));
    expect(b.updateInfo.notice, isNull);
    await _end(tester);
  });
}
