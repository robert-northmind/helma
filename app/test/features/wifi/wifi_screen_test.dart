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
import 'package:gpi_player/features/wifi/presentation/add_network_screen.dart';
import 'package:gpi_player/features/wifi/presentation/wifi_view_model.dart';

import '../../support/fonts.dart';

/// Opens Parent mode → Wi-Fi (unlocked) and waits for the first search.
Future<FakeBackend> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(640, 480);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await loadRealFonts();
  final backend = FakeBackend()
    ..parentPinValue = '1234'
    ..wifiConnectTime = const Duration(milliseconds: 300);
  addTearDown(backend.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        playerBackendProvider.overrideWithValue(backend),
        splashMinTimeProvider.overrideWithValue(Duration.zero),
        screenTransitionProvider.overrideWithValue(Duration.zero),
        wifiRefreshProvider.overrideWithValue(const Duration(hours: 1)),
        addNetworkDoneDelayProvider.overrideWithValue(
          const Duration(milliseconds: 500),
        ),
      ],
      child: const GpiApp(),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(GpiApp)),
  );
  container.read(parentLockProvider.notifier).unlock('1234');
  container.read(appRouterProvider).go(Routes.wifi);
  await _settle(tester);
  return backend;
}

/// Past the fake's delays (search, connect).
Future<void> _settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pumpAndSettle();
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyEvent(k);
  await tester.pump(const Duration(milliseconds: 50)); // fake latency
  await tester.pumpAndSettle();
}

Finder _status(String text) => find.byWidgetPredicate(
  (w) => w is Text && w.key == const ValueKey('wifi-status') && w.data == text,
);

void main() {
  testWidgets('saved networks first, then others nearby', (tester) async {
    await _open(tester);
    expect(_status('Connected to Home'), findsOneWidget);
    expect(find.text('Saved networks'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Not in range'), findsOneWidget); // Cabin
    expect(find.text('Other networks nearby'), findsOneWidget);
    expect(find.text('Café Lumen'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Not supported'), findsOneWidget); // Office
    expect(tester.takeException(), isNull);
    await _end(tester);
  });

  testWidgets('A joins a saved network and shows why it failed', (
    tester,
  ) async {
    await _open(tester);
    await _press(tester, LogicalKeyboardKey.arrowDown); // Home
    await _press(tester, LogicalKeyboardKey.arrowDown); // Grandma
    await _press(tester, LogicalKeyboardKey.enter);
    expect(_status('Connecting to Grandma…'), findsOneWidget);
    expect(find.text('Connecting…'), findsOneWidget);
    await _settle(tester);
    expect(_status('Not connected'), findsOneWidget);
    expect(find.text('Check the password'), findsOneWidget);

    await _press(tester, LogicalKeyboardKey.arrowUp); // Home
    await _press(tester, LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(_status('Connected to Home'), findsOneWidget);
    await _end(tester);
  });

  testWidgets('an open network nearby joins at once', (tester) async {
    final backend = await _open(tester);
    for (var i = 0; i < 4; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown); // Café Lumen
    }
    await _press(tester, LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(_status('Connected to Café Lumen'), findsOneWidget);
    expect(backend.wifiInfo.saved.map((n) => n.name), contains('Café Lumen'));
    await _end(tester);
  });

  testWidgets('one with a password is added from a phone', (tester) async {
    final backend = await _open(tester);
    for (var i = 0; i < 5; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown); // Neighbour 5G
    }
    await _press(tester, LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(find.text('Add network'), findsOneWidget);
    expect(find.text('Waiting for the password…'), findsOneWidget);
    expect(find.textContaining('gpi-music.local:8080/wifi'), findsOneWidget);
    expect(backend.uploadOpen, isTrue);
    expect(backend.wifiInfo.adding?.ssid, 'Neighbour 5G');

    unawaited(backend.phoneSendsPassword('wrong one'));
    await _settle(tester);
    expect(find.textContaining("password didn't work"), findsOneWidget);

    unawaited(backend.phoneSendsPassword('right one'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Connecting to Neighbour 5G…'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 300)); // wifiConnectTime
    expect(find.text('Connected to Neighbour 5G'), findsWidgets);
    // Back to the list on its own, the new network on top.
    await tester.pump(const Duration(milliseconds: 600));
    await _settle(tester);
    expect(find.text('Add network'), findsNothing);
    expect(_status('Connected to Neighbour 5G'), findsOneWidget);
    expect(backend.wifiInfo.adding, isNull);
    expect(backend.uploadOpen, isFalse);
    await _end(tester);
  });

  testWidgets('B leaves Add network and stops waiting', (tester) async {
    final backend = await _open(tester);
    for (var i = 0; i < 5; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown); // Neighbour 5G
    }
    await _press(tester, LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(find.text('Add network'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);
    await _settle(tester);
    expect(find.text('Add network'), findsNothing);
    expect(_status('Connected to Home'), findsOneWidget);
    expect(backend.wifiInfo.adding, isNull);
    await _end(tester);
  });

  testWidgets('offline, the GPi opens its own Wi-Fi for the phone', (
    tester,
  ) async {
    final backend = await _open(tester);
    await _press(tester, LogicalKeyboardKey.arrowDown); // Home
    await _press(tester, LogicalKeyboardKey.arrowDown); // Grandma
    await _press(tester, LogicalKeyboardKey.enter); // fails: offline
    await _settle(tester);
    expect(_status('Not connected'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown); // Neighbour 5G
    }
    await _press(tester, LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(find.text("1. Scan to join the GPi's Wi-Fi"), findsOneWidget);
    expect(find.textContaining('GPi-1A2B'), findsOneWidget);
    expect(find.textContaining('48151623'), findsOneWidget);
    expect(find.text('Same Wi-Fi'), findsOneWidget); // Y

    // A phone joins: the password page's code, through the hotspot.
    backend.phoneJoinsHotspot();
    await _settle(tester);
    expect(find.text('2. Scan again'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(find.text("1. Scan to join the GPi's Wi-Fi"), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('2. Scan again'), findsOneWidget);

    // Wrong, then right: the hotspot goes for each try.
    unawaited(backend.phoneSendsPassword('wrong one'));
    await tester.pump(const Duration(milliseconds: 400));
    await _settle(tester);
    expect(find.textContaining("password didn't work"), findsOneWidget);
    expect(backend.wifiInfo.adding?.hotspot, isNotNull); // back for a retry
    unawaited(backend.phoneSendsPassword('right one'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 600));
    await _settle(tester);
    expect(find.text('Add network'), findsNothing);
    expect(_status('Connected to Neighbour 5G'), findsOneWidget);
    expect(backend.wifiInfo.link, WifiLink.connected);
    await _end(tester);
  });

  testWidgets('Y switches between the same Wi-Fi and the GPi\'s', (
    tester,
  ) async {
    final backend = await _open(tester);
    for (var i = 0; i < 5; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown); // Neighbour 5G
    }
    await _press(tester, LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(find.text('Scan with a phone'), findsOneWidget); // online
    await _press(tester, LogicalKeyboardKey.keyY);
    await _settle(tester);
    expect(find.text("1. Scan to join the GPi's Wi-Fi"), findsOneWidget);
    expect(backend.wifiInfo.link, WifiLink.hotspot);
    await _press(tester, LogicalKeyboardKey.keyY);
    await _settle(tester);
    expect(find.text('Scan with a phone'), findsOneWidget);
    expect(backend.wifiInfo.link, WifiLink.connected);

    // Leaving with the hotspot on ends it.
    await _press(tester, LogicalKeyboardKey.keyY);
    await _settle(tester);
    await _press(tester, LogicalKeyboardKey.escape);
    await _settle(tester);
    expect(backend.wifiInfo.link, WifiLink.connected);
    expect(backend.wifiInfo.adding, isNull);
    await _end(tester);
  });

  testWidgets('X forgets after asking, also the last one', (tester) async {
    final backend = await _open(tester);
    for (var i = 0; i < 3; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown); // Cabin
    }
    await _press(tester, LogicalKeyboardKey.keyX);
    expect(find.text('Forget Cabin?'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowUp); // ignored while asking
    await _press(tester, LogicalKeyboardKey.escape); // keeps it
    expect(find.text('Forget Cabin?'), findsNothing);
    expect(find.text('Cabin'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.keyX);
    await _press(tester, LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(find.text('Cabin'), findsNothing);

    // Grandma, then Home, the last one: the hotspot adds one without.
    await _press(tester, LogicalKeyboardKey.arrowUp);
    await _press(tester, LogicalKeyboardKey.keyX);
    expect(find.text('Forget Grandma?'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    await _settle(tester);
    await _press(tester, LogicalKeyboardKey.arrowUp); // Home
    await _press(tester, LogicalKeyboardKey.keyX);
    expect(find.text('Forget Home?'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(backend.wifiInfo.saved, isEmpty);
    await _end(tester);
  });

  testWidgets('Wi-Fi off and on again', (tester) async {
    final backend = await _open(tester);
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    await _settle(tester);
    expect(_status('Wi-Fi is off'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);
    expect(find.text('Café Lumen'), findsNothing);
    expect(backend.status.value.wifi, WifiState.off);
    await _press(tester, LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(_status('Connected to Home'), findsOneWidget);
    await _end(tester);
  });
}

/// Lets the fake's last answers arrive before the test ends.
Future<void> _end(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}
