import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/app.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/l10n/language.dart';
import 'package:gpi_player/core/router/app_router.dart';
import 'package:gpi_player/features/splash/domain/app_ready_provider.dart';
import 'package:gpi_player/l10n/app_localizations.dart';

class _Broken extends FakeBackend {
  _Broken() : super(latency: Duration.zero);

  @override
  Future<String?> language() async => throw StateError('no service');
}

/// The words of [c]'s current language.
AppLocalizations words(ProviderContainer c) =>
    lookupAppLocalizations(c.read(currentLanguageProvider).locale);

ProviderContainer _container(FakeBackend backend) {
  addTearDown(backend.dispose);
  final c = ProviderContainer(
    overrides: [playerBackendProvider.overrideWithValue(backend)],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test(
    'the stored language is loaded; unknown, missing or failing → English',
    () async {
      for (final (stored, expected) in [
        ('sv', Language.swedish),
        ('de', Language.german),
        ('fr', Language.english),
        (null, Language.english),
      ]) {
        final backend = FakeBackend(latency: Duration.zero)
          ..languageCode = stored;
        expect(
          await _container(backend).read(languageProvider.future),
          expected,
        );
      }
      expect(
        await _container(_Broken()).read(languageProvider.future),
        Language.english,
      );
    },
  );

  test('cycling wraps both ways, saves, and switches the words', () async {
    final backend = FakeBackend(latency: Duration.zero);
    final c = _container(backend);
    await c.read(languageProvider.future);
    final languages = c.read(languageProvider.notifier);
    expect(words(c).settings, 'Settings');

    languages.cycle(-1);
    expect(c.read(languageProvider).value, Language.german);
    expect(words(c).settings, 'Einstellungen');
    languages.cycle(1);
    expect(c.read(languageProvider).value, Language.english);
    languages.cycle(1);
    expect(words(c).settings, 'Inställningar');
    await pumpEventQueue();
    expect(backend.languageCode, 'sv');
  });

  test('the fake keeps the look and language in its settings file', () async {
    final dir = await Directory.systemTemp.createTemp('gpi-settings');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/nested/settings.json');

    final first = FakeBackend(latency: Duration.zero, settingsFile: file);
    expect(await first.language(), isNull, reason: 'nothing stored yet');
    await first.setLanguage('de');
    await first.setTheme('cassette');
    first.dispose();
    expect(jsonDecode(file.readAsStringSync()), {
      'theme': 'cassette',
      'language': 'de',
      'screenSleep': null,
    });

    final next = FakeBackend(latency: Duration.zero, settingsFile: file);
    addTearDown(next.dispose);
    expect(await next.language(), 'de');
    expect(await next.theme(), 'cassette');

    file.writeAsStringSync('not json');
    final broken = FakeBackend(latency: Duration.zero, settingsFile: file);
    addTearDown(broken.dispose);
    expect(await broken.language(), isNull);
  });

  testWidgets('Settings → Language switches every screen and saves', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final backend = FakeBackend();
    addTearDown(backend.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          playerBackendProvider.overrideWithValue(backend),
          splashMinTimeProvider.overrideWithValue(Duration.zero),
          screenTransitionProvider.overrideWithValue(Duration.zero),
        ],
        child: const GpiApp(),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> press(LogicalKeyboardKey k) async {
      await tester.sendKeyEvent(k);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
    }

    // Pocket writes home labels in capitals.
    Finder label(String text) =>
        find.textContaining(RegExp('^$text\$', caseSensitive: false));
    expect(label('Stories'), findsOneWidget);
    await press(LogicalKeyboardKey.arrowLeft); // Settings (wraps)
    await press(LogicalKeyboardKey.enter);
    await press(LogicalKeyboardKey.arrowDown); // Theme
    await press(LogicalKeyboardKey.arrowDown); // Language
    expect(find.text('English'), findsOneWidget);

    await press(LogicalKeyboardKey.arrowRight);
    expect(find.text('Svenska'), findsOneWidget);
    expect(find.text('Inställningar'), findsOneWidget);
    expect(find.text('Språk'), findsOneWidget);
    expect(backend.languageCode, 'sv');

    await press(LogicalKeyboardKey.enter); // A also steps
    expect(find.text('Deutsch'), findsOneWidget);
    expect(find.text('Sprache'), findsOneWidget);
    expect(backend.languageCode, 'de');

    // The selection stays on the row while the words change.
    await press(LogicalKeyboardKey.arrowRight);
    expect(find.text('English'), findsOneWidget);
    await press(LogicalKeyboardKey.arrowLeft);
    expect(find.text('Deutsch'), findsOneWidget);

    await press(LogicalKeyboardKey.escape); // home, in German
    expect(label('Geschichten'), findsOneWidget);
    expect(label('Einstellungen'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
