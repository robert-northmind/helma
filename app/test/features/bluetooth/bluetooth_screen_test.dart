import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/app.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/router/app_router.dart';
import 'package:gpi_player/features/bluetooth/presentation/bluetooth_view_model.dart';
import 'package:gpi_player/features/parent_mode/domain/parent_lock.dart';
import 'package:gpi_player/features/splash/domain/app_ready_provider.dart';

import '../../support/fonts.dart';

FakeBackend _fake() => FakeBackend()
  ..parentPinValue = '1234'
  ..bluetoothFindTime = const Duration(milliseconds: 300)
  ..bluetoothScanTime = const Duration(seconds: 2)
  ..bluetoothPairTime = const Duration(milliseconds: 200)
  ..bluetoothConnectTime = const Duration(milliseconds: 300);

/// Opens Parent mode → Bluetooth (unlocked).
Future<ProviderContainer> _open(WidgetTester tester, FakeBackend b) async {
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
  final container = ProviderScope.containerOf(
    tester.element(find.byType(GpiApp)),
  );
  container.read(parentLockProvider.notifier).unlock('1234');
  container.read(appRouterProvider).go(Routes.bluetooth);
  await tester.pumpAndSettle();
  return container;
}

/// Past the fake's delays (pair, connect).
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
  (w) =>
      w is Text &&
      w.key == const ValueKey('bluetooth-status') &&
      w.data == text,
);

String? _selected(ProviderContainer c) =>
    switch (c.read(bluetoothViewModelProvider).selectedRow) {
      PairedRow(:final device) || FoundRow(:final device) => device.id,
      BluetoothSwitchRow() => null,
    };

/// Leaves the screen and lets the fake's last answers arrive.
Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('searches on opening: my devices, then those nearby', (
    tester,
  ) async {
    final backend = _fake();
    await _open(tester, backend);
    expect(_status('Sound plays on the GPi'), findsOneWidget);
    expect(find.text('My devices'), findsOneWidget);
    expect(find.text('Kids headphones'), findsOneWidget);
    expect(find.text('Kitchen speaker'), findsOneWidget);
    expect(find.text('Not connected'), findsNWidgets(2));
    expect(find.text('Searching…'), findsOneWidget);
    expect(backend.bluetoothInfo.scanning, isTrue);

    await tester.pump(const Duration(milliseconds: 400)); // found some
    await tester.pumpAndSettle();
    expect(find.text('Nearby'), findsOneWidget);
    expect(find.text("Grandpa's headphones"), findsOneWidget);
    expect(find.text('Party box'), findsOneWidget);
    expect(find.text('Headphones'), findsOneWidget); // no name of its own
    expect(find.text('Searching…'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2)); // the search ends
    await tester.pumpAndSettle();
    expect(find.text('Searching…'), findsNothing);
    expect(find.text('Party box'), findsOneWidget);

    await _press(tester, LogicalKeyboardKey.keyY); // again
    expect(find.text('Searching…'), findsOneWidget);
    await _end(tester);
    expect(backend.bluetoothInfo.scanning, isFalse, reason: 'stops on leaving');
  });

  testWidgets('A connects a paired device and moves the sound there', (
    tester,
  ) async {
    final backend = _fake();
    final c = await _open(tester, backend);
    await _press(tester, LogicalKeyboardKey.arrowDown); // Kids headphones
    expect(find.text('Connect'), findsOneWidget); // A's hint
    expect(find.text('Forget'), findsOneWidget); // X's
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Connecting…'), findsOneWidget);
    await _settle(tester);
    expect(find.text('Playing here'), findsOneWidget);
    expect(_status('Sound plays on Kids headphones'), findsOneWidget);
    expect(find.text('Disconnect'), findsOneWidget);
    expect(backend.status.value.audio, AudioRoute.bluetooth);
    expect(find.byKey(const ValueKey('bluetooth-mark')), findsOneWidget);

    // Another one: the first lets go, the new one moves to the top.
    await _press(tester, LogicalKeyboardKey.arrowDown); // Kitchen speaker
    await _press(tester, LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(_status('Sound plays on Kitchen speaker'), findsOneWidget);
    expect(backend.bluetoothInfo.devices.first.id, 'kitchen');
    expect(
      backend.bluetoothInfo.devices.where((d) => d.connected),
      hasLength(1),
    );
    expect(_selected(c), 'kitchen', reason: 'the selection follows it');

    await tester.sendKeyEvent(LogicalKeyboardKey.enter); // disconnects
    await tester.pump(const Duration(milliseconds: 40)); // the fake starts
    await tester.pump(const Duration(milliseconds: 40)); // and is read
    expect(find.text('Disconnecting…'), findsOneWidget);
    await _settle(tester);
    expect(_status('Sound plays on the GPi'), findsOneWidget);
    expect(backend.status.value.audio, AudioRoute.speaker);
    expect(find.byKey(const ValueKey('bluetooth-mark')), findsNothing);
    await _end(tester);
  });

  testWidgets('one nearby pairs: says why it failed, then joins my devices', (
    tester,
  ) async {
    final backend = _fake();
    final c = await _open(tester, backend);
    await tester.pump(const Duration(milliseconds: 400)); // found some
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown); // Party box
    }
    expect(_selected(c), 'party');
    expect(find.text('Pair'), findsOneWidget);
    expect(find.text('Forget'), findsNothing);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Pairing…'), findsOneWidget);
    await _settle(tester);
    expect(find.text("Didn't pair"), findsOneWidget);
    expect(find.text('Put it in pairing mode and try again.'), findsOneWidget);

    await _press(tester, LogicalKeyboardKey.enter); // in pairing mode now
    await tester.pump(const Duration(milliseconds: 250)); // paired
    expect(find.text('Connecting…'), findsOneWidget);
    expect(_selected(c), 'party', reason: 'moved up into my devices');
    await _settle(tester);
    expect(find.text('Playing here'), findsOneWidget);
    expect(backend.bluetoothInfo.devices.first.id, 'party');
    expect(
      backend.bluetoothInfo.nearby.map((d) => d.id),
      isNot(contains('party')),
    );
    expect(_selected(c), 'party');
    expect(find.text('Disconnect'), findsOneWidget);
    await _end(tester);
  });

  testWidgets('X forgets after asking', (tester) async {
    final backend = _fake();
    await _open(tester, backend);
    await _press(tester, LogicalKeyboardKey.arrowDown); // Kids headphones
    await _press(tester, LogicalKeyboardKey.keyX);
    expect(find.text('Forget Kids headphones?'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowDown); // ignored
    await _press(tester, LogicalKeyboardKey.escape); // keeps it
    expect(find.text('Forget Kids headphones?'), findsNothing);
    expect(find.text('Kids headphones'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.keyX);
    await _press(tester, LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(find.text('Kids headphones'), findsNothing);
    expect(backend.bluetoothInfo.devices.map((d) => d.id), ['kitchen']);
    await _end(tester);
  });

  testWidgets('off disconnects and hides the lists; on searches again', (
    tester,
  ) async {
    final backend = _fake();
    await _open(tester, backend);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter); // Kids headphones
    await _settle(tester);
    expect(backend.status.value.audio, AudioRoute.bluetooth);

    await _press(tester, LogicalKeyboardKey.arrowUp);
    await _press(tester, LogicalKeyboardKey.arrowLeft); // off
    await _settle(tester);
    expect(_status('Bluetooth is off'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);
    expect(find.text('Kids headphones'), findsNothing);
    expect(find.textContaining('Turn it on'), findsOneWidget);
    expect(find.text('Search'), findsNothing); // no Y
    expect(backend.status.value.audio, AudioRoute.speaker);

    await _press(tester, LogicalKeyboardKey.enter); // on
    await tester.pump(const Duration(milliseconds: 100));
    expect(backend.bluetoothInfo.scanning, isTrue);
    await _settle(tester);
    expect(find.text('Kids headphones'), findsOneWidget);
    await _end(tester);
  });

  testWidgets('nothing nearby: says how to make it findable', (tester) async {
    final backend = _fake()..bluetoothFound = const [];
    await _open(tester, backend);
    expect(find.text('Searching…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.textContaining('in pairing mode. Y searches'), findsOneWidget);
    await _end(tester);
  });

  testWidgets('without Bluetooth to use it says so', (tester) async {
    final backend = _fake()
      ..bluetoothInfo = const BluetoothInfo(enabled: true, available: false);
    await _open(tester, backend);
    expect(_status("Bluetooth isn't available right now"), findsOneWidget);
    expect(find.text('My devices'), findsNothing);
    expect(find.text('Search'), findsNothing);
    await _end(tester);
  });
}
