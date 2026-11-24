import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/l10n/app_localizations.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/theme/app_theme.dart';
import 'package:gpi_player/features/library/presentation/library_screen.dart';
import 'package:gpi_player/features/library/presentation/library_view_model.dart';

const Shelf _music = (kind: ItemKind.album, series: null);

void main() {
  testWidgets('covers glide, then stop drawing; holding keeps stepping', (
    tester,
  ) async {
    tester.view.physicalSize = screenSize;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final backend = FakeBackend(latency: Duration.zero);
    addTearDown(backend.dispose);
    final container = ProviderContainer(
      overrides: [playerBackendProvider.overrideWithValue(backend)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: Look.pocket.style.materialTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const LibraryScreen(kind: ItemKind.album),
        ),
      ),
    );
    await tester.pumpAndSettle();
    int selected() => container.read(libraryViewModelProvider(_music)).selected;
    final n = container.read(libraryViewModelProvider(_music)).entries.length;

    // Fast taps each count at once; the strip catches up, then goes idle.
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(selected(), 3);
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);

    // Left from the first cover wraps to the last.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(selected(), n - 1);
    await tester.pumpAndSettle();

    // Held: one step now, repeats after 350 ms every 150 ms, none after.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 300));
    expect(selected(), 0);
    await tester.pump(const Duration(milliseconds: 300)); // 600 ms
    expect(selected(), 1);
    await tester.pump(const Duration(milliseconds: 100)); // 700 ms
    expect(selected(), 2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(seconds: 1));
    expect(selected(), 2);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
