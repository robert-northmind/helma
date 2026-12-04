import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/theme/app_theme.dart';
import 'package:gpi_player/core/widgets/status_bar.dart';

void main() {
  testWidgets('time once the clock is set; Wi-Fi icon per state', (
    tester,
  ) async {
    final backend = FakeBackend();
    addTearDown(backend.dispose);
    Future<void> show(DeviceStatus s, {bool screenOn = true}) async {
      backend.status.value = s;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [playerBackendProvider.overrideWithValue(backend)],
          child: MaterialApp(
            theme: Look.pocket.style.materialTheme(),
            home: TickerMode(enabled: screenOn, child: const StatusBar()),
          ),
        ),
      );
    }

    final time = find.textContaining(RegExp(r'^\d\d:\d\d$'));

    await show(const DeviceStatus(wifi: WifiState.searching, clockSet: false));
    expect(time, findsNothing);
    expect(find.byIcon(Icons.wifi_find), findsOneWidget);

    await show(const DeviceStatus(wifi: WifiState.off, clockSet: false));
    expect(find.byIcon(Icons.wifi_off), findsOneWidget);

    await show(
      const DeviceStatus(wifi: WifiState.connected, bars: 2, clockSet: true),
    );
    expect(time, findsOneWidget);
    expect(find.byIcon(Icons.network_wifi_2_bar), findsOneWidget);

    // Asleep: no clock timer left running.
    await show(
      const DeviceStatus(wifi: WifiState.connected, bars: 4, clockSet: true),
      screenOn: false,
    );
    expect(find.byIcon(Icons.signal_wifi_4_bar), findsOneWidget);
  });

  testWidgets('a Bluetooth mark while a Bluetooth device plays, in each look', (
    tester,
  ) async {
    final backend = FakeBackend();
    addTearDown(backend.dispose);
    const mark = ValueKey('bluetooth-mark');
    for (final look in Look.values) {
      backend.status.value = const DeviceStatus(
        wifi: WifiState.connected,
        bars: 3,
        clockSet: true,
      );
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(look),
          overrides: [playerBackendProvider.overrideWithValue(backend)],
          child: MaterialApp(
            theme: look.style.materialTheme(),
            home: const StatusBar(),
          ),
        ),
      );
      expect(find.byKey(mark), findsNothing, reason: look.id);
      backend.status.value = backend.status.value.copyWith(
        audio: AudioRoute.bluetooth,
      );
      await tester.pump();
      expect(find.byKey(mark), findsOneWidget, reason: look.id);
      expect(tester.getSize(find.byKey(mark)).height, lessThan(24));
      expect(tester.takeException(), isNull);
    }
  });
}
