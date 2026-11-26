import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/app.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/router/app_router.dart';
import 'package:gpi_player/features/learn/domain/games.dart';
import 'package:gpi_player/features/learn/domain/learn_providers.dart';
import 'package:gpi_player/features/learn/presentation/clock_set_view_model.dart';
import 'package:gpi_player/features/learn/presentation/quiz_view_model.dart';
import 'package:gpi_player/features/parent_mode/domain/parent_lock.dart';
import 'package:gpi_player/features/splash/domain/app_ready_provider.dart';

import '../support/fonts.dart';

Future<void> _press(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyEvent(k);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

/// Walks the learning games through the app, fails on any layout overflow
/// and writes `build/screens/learn/<name>.png`.
void main() {
  testWidgets('the learning games lay out and play through', (tester) async {
    tester.view.physicalSize = const Size(640, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadRealFonts();
    final backend = FakeBackend();
    addTearDown(backend.dispose);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: ProviderScope(
          overrides: [
            playerBackendProvider.overrideWithValue(backend),
            splashMinTimeProvider.overrideWithValue(Duration.zero),
            screenTransitionProvider.overrideWithValue(Duration.zero),
            learnRandomProvider.overrideWithValue(Random(5)),
            learnPaceProvider.overrideWithValue(Duration.zero),
            learnRollProvider.overrideWithValue(Duration.zero),
          ],
          child: const GpiApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(GpiApp)),
    );

    Future<void> shot(String name) async {
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: name);
      // The pictures are decoded outside the test's fake time.
      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await tester.pumpAndSettle();
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        final dir = Directory('build/screens/learn');
        await dir.create(recursive: true);
        await File('${dir.path}/$name.png')
            .writeAsBytes(png!.buffer.asUint8List());
        image.dispose();
      });
    }

    await _press(tester, LogicalKeyboardKey.arrowDown); // Learn
    await _press(tester, LogicalKeyboardKey.enter);
    await shot('0-menu');
    expect(backend.said.last, ['fx_start', 'menu']);

    // The games in the menu's order; the cursor walks along with them.
    for (final game in LearnGame.values) {
      // The very first press goes to the first game.
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(backend.said.last, [game.nameClip]);
      await _press(tester, LogicalKeyboardKey.enter);
      final name = '${game.index + 1}-${game.name}';
      switch (game) {
        case LearnGame.track:
          await shot(name);
          await _press(tester, LogicalKeyboardKey.enter);
          await _press(tester, LogicalKeyboardKey.arrowRight);
          await shot('$name-step');
        case LearnGame.set:
          final provider = clockSetViewModelProvider;
          await shot(name);
          await _press(tester, LogicalKeyboardKey.enter); // wrong time
          expect(container.read(provider).tries, 1);
          while (container.read(provider).phase != SetPhase.done) {
            final s = container.read(provider);
            await _press(
              tester,
              s.minutes % 720 == s.target.minutes
                  ? LogicalKeyboardKey.enter
                  : LogicalKeyboardKey.arrowRight,
            );
          }
          await shot('$name-done');
        default:
          final provider = quizViewModelProvider(game);
          await shot(name);
          // One wrong choice, then every question right to the end.
          await _press(tester, LogicalKeyboardKey.arrowRight);
          final first = container.read(provider);
          expect(first.selected, 0, reason: 'the first press: the first card');
          if (first.task.answer == 0) {
            await _press(tester, LogicalKeyboardKey.arrowRight);
          }
          await _press(tester, LogicalKeyboardKey.enter);
          expect(container.read(provider).gone, hasLength(1));
          await shot('$name-again');
          while (container.read(provider).phase != QuizPhase.done) {
            final s = container.read(provider);
            await _press(
              tester,
              s.selected == s.task.answer
                  ? LogicalKeyboardKey.enter
                  : LogicalKeyboardKey.arrowRight,
            );
          }
          await shot('$name-done');
      }
      // Back to the games; the visit ends itself after three rounds.
      container.read(learnVisitProvider.notifier).start();
      await _press(tester, LogicalKeyboardKey.escape);
    }
    // What a parent sees of it, in Parent mode.
    final router = container.read(appRouterProvider);
    router.go(Routes.parentMode);
    await tester.pumpAndSettle();
    container.read(parentLockProvider.notifier).unlock('1234');
    router.go(Routes.learning);
    await shot('9-parent');
    expect(find.text('Wie viele?'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown);
    }
    await shot('9-parent-tips');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
