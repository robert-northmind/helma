import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/l10n/app_localizations.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/theme/app_theme.dart';
import 'package:gpi_player/features/manage_library/presentation/manage_library_screen.dart';
import 'package:gpi_player/features/manage_library/presentation/manage_library_view_model.dart';
import 'package:gpi_player/features/manage_library/presentation/widgets/qr_code.dart';

import '../../support/fonts.dart';

class _FailingBackend extends FakeBackend {
  _FailingBackend() : super(latency: Duration.zero);

  @override
  Future<UploadInfo> uploadInfo() async => throw Exception('no service');
}

void main() {
  Future<FakeBackend> show(WidgetTester tester, {FakeBackend? backend}) async {
    tester.view.physicalSize = screenSize;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadRealFonts();
    backend ??= FakeBackend(latency: Duration.zero);
    addTearDown(backend.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [playerBackendProvider.overrideWithValue(backend)],
        child: MaterialApp(
          theme: Look.pocket.style.materialTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const ManageLibraryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return backend;
  }

  /// What the screen shows; the fake's own calls would wait on the fake clock.
  String shownCode(WidgetTester tester) => tester
      .widget<Text>(find.textContaining('Code: '))
      .data!
      .substring('Code: '.length);
  String shownLink(WidgetTester tester) =>
      tester.widget<QrCodeView>(find.byType(QrCodeView)).data;

  testWidgets('QR code of the link, the address and the code', (tester) async {
    await show(tester);

    expect(shownLink(tester), startsWith('http://192.168.1.50:8080/?t='));
    expect(
      find.textContaining('or open gpi-music.local:8080 on a computer'),
      findsOneWidget,
    );
    expect(shownCode(tester), matches(RegExp(r'^\d{4}$')));
    expect(find.text('New code'), findsOneWidget);
  });

  testWidgets('opens the upload site while shown, closes it after', (
    tester,
  ) async {
    final backend = await show(tester);
    expect(backend.uploadOpen, isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(backend.uploadOpen, isFalse);
  });

  testWidgets('Y gets a new code and link', (tester) async {
    await show(tester);
    final code = shownCode(tester);
    final link = shownLink(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyY);
    await tester.pumpAndSettle();

    expect(shownCode(tester), isNot(code));
    expect(shownLink(tester), isNot(link));
  });

  testWidgets('without Wi-Fi asks for it; the QR code comes with Wi-Fi', (
    tester,
  ) async {
    final backend = FakeBackend(latency: Duration.zero);
    backend.status.value = const DeviceStatus(
      wifi: WifiState.disconnected,
      clockSet: false,
    );
    await show(tester, backend: backend);

    expect(
      find.text('Connect the GPi to Wi-Fi to manage the library'),
      findsOneWidget,
    );
    expect(find.byType(QrCodeView), findsNothing);
    expect(find.text('New code'), findsNothing);

    backend.status.value = const DeviceStatus(
      wifi: WifiState.connected,
      bars: 3,
      clockSet: true,
    );
    await tester.pumpAndSettle();
    expect(find.byType(QrCodeView), findsOneWidget);
    expect(
      find.text('Connect the GPi to Wi-Fi to manage the library'),
      findsNothing,
    );
  });

  testWidgets('says so when the service does not answer', (tester) async {
    await show(tester, backend: _FailingBackend());
    expect(find.textContaining('Something went wrong'), findsOneWidget);
    expect(find.byType(QrCodeView), findsNothing);
  });

  test('view model: loads, then newCode replaces the code', () async {
    final backend = FakeBackend(latency: Duration.zero);
    final container = ProviderContainer(
      overrides: [playerBackendProvider.overrideWithValue(backend)],
    );
    addTearDown(container.dispose);
    final sub = container.listen(manageLibraryViewModelProvider, (_, _) {});
    expect(sub.read().info, isNull);
    await pumpEventQueue();
    final first = sub.read().info!;
    expect(first.url, contains(':8080/?t='));
    expect(first.code, hasLength(4));

    await container.read(manageLibraryViewModelProvider.notifier).newCode();
    await pumpEventQueue();
    expect(sub.read().info!.code, isNot(first.code));
    expect(sub.read().info!.url, isNot(first.url));
    expect(sub.read().failed, isFalse);
  });
}
