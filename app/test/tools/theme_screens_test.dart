import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/app.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/l10n/language.dart';
import 'package:gpi_player/core/router/app_router.dart';
import 'package:gpi_player/core/theme/app_theme.dart';
import 'package:gpi_player/features/parent_mode/domain/parent_lock.dart';
import 'package:gpi_player/features/splash/domain/app_ready_provider.dart';
import 'package:gpi_player/features/splash/presentation/splash_screen.dart';
import 'package:gpi_player/features/update/domain/update_status.dart';
import 'package:gpi_player/features/update/presentation/updating_screen.dart';
import 'package:gpi_player/l10n/app_localizations.dart';

import '../support/fonts.dart';

/// Names as long as a parent might type, to show text is cut, not spilled.
/// The ids are the fake's own, so it can play them.
class _LongNames extends FakeBackend {
  static const _long =
      'The Extraordinarily Long Adventures of a Very Small Fox Who '
      'Wanted to See the Sea Before Winter Came to the Forest';

  @override
  String trackTitle(String itemId, int track, String title) =>
      '$title: In Which a Great Deal Happens and Then Some More';

  @override
  Future<Library> library() async => const Library(
    items: [
      LibraryItem(
        id: 'conni-1',
        title: _long,
        kind: ItemKind.audiobook,
        trackCount: 12,
        series: 'A Series Whose Name Goes On and On and On Without End',
        resumeTrack: 3,
        resumeTrackTitle: 'Chapter Four: In Which Nothing Much Happens at All',
        resumePosition: Duration(minutes: 3, seconds: 41),
      ),
      LibraryItem(
        id: 'conni-2',
        title: '$_long, Part Two',
        kind: ItemKind.audiobook,
        trackCount: 1,
        series: 'A Series Whose Name Goes On and On and On Without End',
      ),
      LibraryItem(
        id: 'songs',
        title: 'Songs for Rainy Afternoons and Very Long Car Journeys',
        kind: ItemKind.album,
        trackCount: 8,
      ),
    ],
  );
}

/// Nothing in the library, and no Wi-Fi.
class _EmptyOffline extends FakeBackend {
  _EmptyOffline() {
    parentPinValue = '1000';
    status.value = const DeviceStatus(
      wifi: WifiState.disconnected,
      bars: 0,
      clockSet: true,
    );
    // Hot, short of power, and nothing read about memory or the version.
    device = const DeviceInfo(
      storageFree: 512000000,
      storageTotal: 15500000000,
      temperature: 81.2,
      power: PowerState.low,
      wifiConnected: false,
      uptime: Duration(days: 12, hours: 5),
    );
  }

  @override
  Future<Library> library() async => const Library(items: []);
}

/// Bluetooth with quick fake delays.
FakeBackend _bluetooth([FakeBackend? backend]) => (backend ?? FakeBackend())
  ..parentPinValue = '1234'
  ..bluetoothFindTime = const Duration(milliseconds: 300)
  ..bluetoothScanTime = const Duration(seconds: 3)
  ..bluetoothPairTime = const Duration(milliseconds: 200)
  ..bluetoothConnectTime = const Duration(milliseconds: 300);

/// Bluetooth devices with names as long as a phone lets one be set.
FakeBackend _longBluetooth() {
  const long = 'The Very Long Name of the Wireless Headphones in the Children';
  return _bluetooth()
    ..bluetoothInfo = const BluetoothInfo(
      enabled: true,
      available: true,
      devices: [
        BluetoothDevice(id: 'long-1', name: '$long\'s Room Upstairs'),
        BluetoothDevice(
          id: 'long-2',
          name: 'A Speaker With an Even Longer Name Than the Headphones Have',
          kind: BluetoothKind.speaker,
          error: BluetoothError.pairedElsewhere,
        ),
      ],
    )
    ..bluetoothFound = const [
      BluetoothDevice(id: 'long-3', name: '$long, Second Pair'),
    ];
}

/// Opens Parent mode → [path] (unlocked) straight away.
Future<void> _openParent(WidgetTester tester, String path) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(GpiApp)),
  );
  container.read(parentLockProvider.notifier).unlock('1234');
  container.read(appRouterProvider).go(path);
  await tester.pumpAndSettle();
}

Future<GlobalKey> _start(
  WidgetTester tester,
  FakeBackend backend,
  Look look,
  Language language,
) async {
  tester.view.physicalSize = const Size(640, 480);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await loadRealFonts();
  backend.themeName = look.id;
  backend.languageCode = language.code;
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
        ],
        child: const GpiApp(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return key;
}

/// Unmounts, with the fake player paused so its clock stops.
Future<void> _end(WidgetTester tester, FakeBackend backend) async {
  if (backend.state.value.playing) {
    unawaited(backend.togglePause());
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 50)); // fake latency
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyEvent(k);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

/// Checks the screen laid out in [look] and [language], and writes it to
/// `build/screens/themes/<language>/<look>-<name>.png`.
Future<void> _shot(
  WidgetTester tester,
  GlobalKey key,
  Look look,
  Language language,
  String name,
) async {
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: name);
  // The look and language actually in use, not the fallbacks.
  final context = find.byType(Scaffold).evaluate().last;
  expect(HelmaStyle.of(context).look, look, reason: name);
  expect(Localizations.localeOf(context), language.locale, reason: name);
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('build/screens/themes/${language.code}');
    await dir.create(recursive: true);
    await File('${dir.path}/${look.id}-$name.png')
        .writeAsBytes(png!.buffer.asUint8List());
    image.dispose();
  });
}

/// Walks the main screens in each look and language and writes
/// `build/screens/themes/<language>/<look>-<screen>.png`. Fails on any
/// layout overflow.
void main() {
  for (final language in Language.values) {
    final l10n = lookupAppLocalizations(language.locale);
    for (final look in Look.values) {
      _walk(look, language, l10n);
    }
  }
}

void _walk(Look look, Language language, AppLocalizations l10n) {
  final tag = '${language.code} ${look.id}';
  {
    testWidgets('$tag: every screen lays out', (tester) async {
      final backend = FakeBackend();
      final key = await _start(tester, backend, look, language);
      Future<void> shot(String name) =>
          _shot(tester, key, look, language, name);

      await shot('1-home');
      await _press(tester, LogicalKeyboardKey.enter); // Stories
      await shot('2-stories');
      await _press(tester, LogicalKeyboardKey.arrowRight);
      await shot('3-stories-next');
      await _press(tester, LogicalKeyboardKey.enter); // a cover's page
      await shot('4-page');
      await _press(tester, LogicalKeyboardKey.enter); // play
      await tester.pump(const Duration(seconds: 3));
      await shot('5-now-playing');
      await _press(tester, LogicalKeyboardKey.escape);
      await _press(tester, LogicalKeyboardKey.escape);
      await _press(tester, LogicalKeyboardKey.escape); // home
      await _press(tester, LogicalKeyboardKey.arrowRight); // Music
      await _press(tester, LogicalKeyboardKey.enter);
      await shot('6-music');
      await _press(tester, LogicalKeyboardKey.enter); // an album's songs
      for (var i = 0; i < 6; i++) {
        await _press(tester, LogicalKeyboardKey.arrowDown); // scrolls
      }
      await shot('6b-songs');
      await _press(tester, LogicalKeyboardKey.escape);
      await _press(tester, LogicalKeyboardKey.escape);
      await _press(tester, LogicalKeyboardKey.arrowRight); // Learn
      await shot('6c-home-learn');
      await _press(tester, LogicalKeyboardKey.arrowRight); // Settings
      await shot('7-home-settings');
      await _press(tester, LogicalKeyboardKey.enter);
      expect(find.text(l10n.settings), findsOneWidget);
      await shot('8-settings'); // Theme
      await _press(tester, LogicalKeyboardKey.arrowDown); // Language
      expect(find.text(language.name), findsOneWidget);
      await shot('8b-settings-language');
      await _press(tester, LogicalKeyboardKey.arrowDown); // Screen timeout
      expect(find.text(l10n.minutesShort(2)), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(find.text(l10n.minutesShort(5)), findsOneWidget);
      await shot('8d-settings-screen-timeout');
      await _press(tester, LogicalKeyboardKey.arrowDown); // Parent mode
      await _press(tester, LogicalKeyboardKey.arrowDown); // Device info
      await shot('8c-settings-end');
      await _press(tester, LogicalKeyboardKey.enter); // Device info
      expect(find.text(l10n.deviceInfo), findsOneWidget);
      await shot('9b-device-info');
      for (var i = 0; i < 4; i++) {
        await _press(tester, LogicalKeyboardKey.arrowDown); // scrolls
      }
      await shot('9c-device-info-end');
      await _press(tester, LogicalKeyboardKey.escape);
      await _press(tester, LogicalKeyboardKey.arrowUp); // Parent mode
      await _press(tester, LogicalKeyboardKey.enter);
      expect(find.text(l10n.chooseParentPin), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.arrowUp); // 1
      await _press(tester, LogicalKeyboardKey.arrowRight);
      await shot('9d-parent-pin-choose');
      for (var i = 0; i < 3; i++) {
        await _press(tester, LogicalKeyboardKey.enter); // 1000
      }
      expect(find.text(l10n.repeatPin), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.arrowUp);
      for (var i = 0; i < 4; i++) {
        await _press(tester, LogicalKeyboardKey.enter);
      }
      expect(find.text(l10n.manageLibrary), findsOneWidget);
      await shot('9e-parent-mode');
      await _press(tester, LogicalKeyboardKey.enter); // Timer
      expect(find.text(l10n.timerWhenUp), findsOneWidget);
      await shot('9e1-timer');
      await _press(tester, LogicalKeyboardKey.escape);
      for (var i = 0; i < 5; i++) {
        await _press(tester, LogicalKeyboardKey.arrowDown); // Max volume
      }
      expect(find.text(l10n.maxVolume), findsOneWidget);
      await shot('9e2-parent-max-volume');
      await _press(tester, LogicalKeyboardKey.enter);
      expect(find.text(l10n.volumeInUse), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.arrowRight); // headphones
      expect(find.text(l10n.headphones), findsNWidgets(2));
      await shot('9e3-max-volume');
      await _press(tester, LogicalKeyboardKey.arrowLeft); // speaker again
      await _press(tester, LogicalKeyboardKey.escape);
      for (var i = 0; i < 5; i++) {
        await _press(tester, LogicalKeyboardKey.arrowUp);
      }
      for (var i = 0; i < 3; i++) {
        await _press(tester, LogicalKeyboardKey.arrowDown); // Wi-Fi
      }
      await _press(tester, LogicalKeyboardKey.enter);
      await tester.pump(const Duration(seconds: 1)); // the first search
      expect(find.text(l10n.wifi), findsWidgets);
      expect(find.text(l10n.manageLibrary), findsNothing);
      await shot('9f-wifi');
      for (var i = 0; i < 2; i++) {
        await _press(tester, LogicalKeyboardKey.arrowDown); // Grandma
      }
      await _press(tester, LogicalKeyboardKey.enter);
      await tester.pump(const Duration(seconds: 3)); // fails
      await shot('9g-wifi-wrong-password');
      await _press(tester, LogicalKeyboardKey.keyX);
      await shot('9h-wifi-forget');
      await _press(tester, LogicalKeyboardKey.escape); // keeps it
      for (var i = 0; i < 6; i++) {
        await _press(tester, LogicalKeyboardKey.arrowDown); // scrolls
      }
      await shot('9i-wifi-nearby');
      unawaited(backend.connectWifi(id: 'home')); // back online
      await tester.pump(const Duration(seconds: 3));
      await _press(tester, LogicalKeyboardKey.arrowUp); // Neighbour 5G
      await _press(tester, LogicalKeyboardKey.enter); // Add network
      await tester.pump(const Duration(milliseconds: 300));
      await shot('9j-add-network');
      unawaited(backend.phoneSendsPassword('wrong'));
      await tester.pump(const Duration(seconds: 3));
      await shot('9k-add-network-wrong-password');
      await _press(tester, LogicalKeyboardKey.keyY); // Helma's own Wi-Fi
      await tester.pump(const Duration(milliseconds: 300));
      await shot('9l-add-network-hotspot');
      backend.phoneJoinsHotspot();
      await tester.pump(const Duration(milliseconds: 300));
      await shot('9m-add-network-hotspot-page');
      await _press(tester, LogicalKeyboardKey.escape); // the Wi-Fi list
      await _press(tester, LogicalKeyboardKey.escape);
      await _press(tester, LogicalKeyboardKey.arrowUp); // Learn
      await _press(tester, LogicalKeyboardKey.arrowUp); // Manage library
      await _press(tester, LogicalKeyboardKey.enter);
      expect(find.text(l10n.scanWithPhone), findsOneWidget);
      await shot('9-manage-library');
      await _end(tester, backend);
    });

    testWidgets('$tag: empty shelves and no Wi-Fi lay out', (tester) async {
      final backend = _EmptyOffline();
      final key = await _start(tester, backend, look, language);
      Future<void> shot(String name) =>
          _shot(tester, key, look, language, name);

      await _press(tester, LogicalKeyboardKey.enter); // Stories
      expect(find.text(l10n.noStoriesYet), findsOneWidget);
      await shot('10-empty-stories');
      await _press(tester, LogicalKeyboardKey.keyX);
      expect(find.text(l10n.nothingPlayedYet), findsOneWidget);
      await shot('11-nothing-played');
      await _press(tester, LogicalKeyboardKey.space); // home
      await _press(tester, LogicalKeyboardKey.arrowLeft); // Settings
      await _press(tester, LogicalKeyboardKey.enter);
      for (var i = 0; i < 3; i++) {
        await _press(tester, LogicalKeyboardKey.arrowDown);
      }
      await _press(tester, LogicalKeyboardKey.enter); // Parent mode
      expect(find.text(l10n.enterParentPin), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        await _press(tester, LogicalKeyboardKey.enter); // 0000: wrong
      }
      expect(find.text(l10n.wrongPin), findsOneWidget);
      await shot('12a-parent-pin-wrong');
      for (final _ in [1, 2]) {
        for (var i = 0; i < 4; i++) {
          await _press(tester, LogicalKeyboardKey.enter);
        }
      }
      expect(find.text(l10n.pinWait(30)), findsOneWidget);
      await shot('12b-parent-pin-wait');
      backend.parentPinWaitOver();
      await _press(tester, LogicalKeyboardKey.escape);
      await _press(tester, LogicalKeyboardKey.enter); // asks again
      await _press(tester, LogicalKeyboardKey.arrowUp); // 1
      for (var i = 0; i < 4; i++) {
        await _press(tester, LogicalKeyboardKey.enter); // 1000
      }
      await _press(tester, LogicalKeyboardKey.arrowDown); // past Timer
      await _press(tester, LogicalKeyboardKey.enter); // Manage library
      expect(find.text(l10n.connectWifi), findsOneWidget);
      await shot('12-manage-library-offline');
      await _press(tester, LogicalKeyboardKey.escape);
      await _press(tester, LogicalKeyboardKey.escape); // locks
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await _press(tester, LogicalKeyboardKey.enter); // Device info
      expect(find.text(l10n.notConnected), findsOneWidget);
      await shot('13-device-info-offline');
      await _end(tester, backend);
    });

    testWidgets('$tag: Spotify covers, a cast album and saving lay out', (
      tester,
    ) async {
      final backend = FakeBackend(spotifyStart: const Duration(seconds: 1));
      final key = await _start(tester, backend, look, language);
      Future<void> shot(String name) =>
          _shot(tester, key, look, language, name);

      await _press(tester, LogicalKeyboardKey.enter); // Stories
      for (var i = 0; i < 2; i++) {
        await _press(tester, LogicalKeyboardKey.arrowRight); // Penny Pig
      }
      await _press(tester, LogicalKeyboardKey.enter);
      await _press(tester, LogicalKeyboardKey.arrowLeft); // Windy Castle
      expect(find.text('Windy Castle'), findsOneWidget);
      await shot('14-spotify-in-series');
      await _press(tester, LogicalKeyboardKey.enter); // its page
      await shot('14b-spotify-page');
      await _press(tester, LogicalKeyboardKey.enter); // play
      // Spotify loads it first: dots where play/pause is.
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(l10n.startingToPlay), findsOneWidget);
      await shot('14b2-spotify-loading');
      await tester.pump(const Duration(seconds: 3));
      expect(find.text(l10n.startingToPlay), findsNothing);
      await shot('14c-spotify-now-playing');
      await _press(tester, LogicalKeyboardKey.space); // home
      await _press(tester, LogicalKeyboardKey.arrowRight); // Music
      await _press(tester, LogicalKeyboardKey.enter);
      for (var i = 0; i < 2; i++) {
        await _press(tester, LogicalKeyboardKey.arrowLeft); // Summer Hits
      }
      expect(find.text('Summer Hits'), findsOneWidget);
      await shot('14d-spotify-on-shelf');

      // No Wi-Fi: Spotify covers are dimmed, and starting one says why not.
      backend.status.value = const DeviceStatus(
        wifi: WifiState.disconnected,
        clockSet: true,
      );
      await tester.pump(const Duration(milliseconds: 100));
      await shot('14e-spotify-offline');
      await _press(tester, LogicalKeyboardKey.enter); // its songs
      await _press(tester, LogicalKeyboardKey.enter); // A: play
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text(l10n.spotifyNeedsWifi), findsOneWidget);
      await shot('14f-spotify-needs-wifi');
      await tester.pump(const Duration(seconds: 5));
      expect(find.text(l10n.spotifyNeedsWifi), findsNothing);
      await _press(tester, LogicalKeyboardKey.escape);
      backend.status.value = const DeviceStatus(
        wifi: WifiState.connected,
        bars: 3,
        clockSet: true,
      );
      await tester.pump(const Duration(milliseconds: 100));

      backend.castFromPhone(); // a phone starts an album on Helma
      await tester.pump(const Duration(milliseconds: 100));
      await _press(tester, LogicalKeyboardKey.keyX);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text(l10n.save), findsOneWidget);
      await shot('15-cast-now-playing');
      await _press(tester, LogicalKeyboardKey.keyY);
      expect(find.text(l10n.saveWhere), findsOneWidget);
      await shot('15b-save-shelf');
      await _press(tester, LogicalKeyboardKey.enter);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      expect(find.text(l10n.newSeries('The Acorns')), findsOneWidget);
      await shot('15c-save-series');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(l10n.saving), findsOneWidget);
      await shot('15d-saving');
      await tester.pump(const Duration(seconds: 2));
      await shot('15e-saved-now-playing');
      expect(find.text(l10n.save), findsNothing);

      // A save that fails.
      backend.castFromPhone();
      backend.spotifySaveError = SpotifySaveError.failed;
      await tester.pump(const Duration(milliseconds: 100));
      await _press(tester, LogicalKeyboardKey.keyY);
      await _press(tester, LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text(l10n.saveFailed), findsOneWidget);
      await shot('15f-save-failed');
      await _end(tester, backend);
    });

    testWidgets('$tag: Bluetooth lays out', (tester) async {
      final backend = _bluetooth();
      final key = await _start(tester, backend, look, language);
      Future<void> shot(String name) =>
          _shot(tester, key, look, language, name);

      await _openParent(tester, Routes.bluetooth);
      expect(find.text(l10n.myDevices), findsOneWidget);
      await shot('16-bluetooth-searching');
      await tester.pump(const Duration(milliseconds: 400)); // found some
      expect(find.text('Party box'), findsOneWidget);
      await shot('16a-bluetooth-nearby');
      await _press(tester, LogicalKeyboardKey.arrowDown); // Kids headphones
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(l10n.connecting), findsOneWidget);
      await shot('16b-bluetooth-connecting');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(l10n.playingHere), findsOneWidget);
      await shot('16c-bluetooth-playing');
      for (var i = 0; i < 3; i++) {
        await _press(tester, LogicalKeyboardKey.arrowDown); // Party box
      }
      await _press(tester, LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 400)); // won't pair
      expect(find.text(l10n.btPairingMode), findsOneWidget);
      await shot('16d-bluetooth-error');
      for (var i = 0; i < 3; i++) {
        await _press(tester, LogicalKeyboardKey.arrowUp); // Kids headphones
      }
      await _press(tester, LogicalKeyboardKey.keyX);
      expect(find.text(l10n.forgetDevice('Kids headphones')), findsOneWidget);
      await shot('16e-bluetooth-forget');
      await _press(tester, LogicalKeyboardKey.escape); // keeps them
      await tester.pump(const Duration(seconds: 3)); // the search ends

      await _openParent(tester, Routes.maxVolume);
      for (var i = 0; i < 3; i++) {
        await _press(tester, LogicalKeyboardKey.arrowDown); // Bluetooth
      }
      expect(find.text(l10n.bluetoothVolumeNote), findsOneWidget);
      await shot('16f-max-volume-bluetooth');
      await _openParent(tester, Routes.parentMode);
      for (var i = 0; i < 4; i++) {
        await _press(tester, LogicalKeyboardKey.arrowDown); // Bluetooth
      }
      expect(find.text('Kids headphones'), findsOneWidget);
      await shot('16g-parent-mode-bluetooth');

      await _press(tester, LogicalKeyboardKey.enter);
      await _press(tester, LogicalKeyboardKey.arrowLeft); // off
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(l10n.bluetoothIsOff), findsOneWidget);
      await shot('16h-bluetooth-off');
      await _end(tester, backend);
    });

    testWidgets('$tag: Bluetooth with long names, or none, lays out', (
      tester,
    ) async {
      final backend = _longBluetooth()..bluetoothFound = const [];
      final key = await _start(tester, backend, look, language);
      Future<void> shot(String name) =>
          _shot(tester, key, look, language, name);

      await _openParent(tester, Routes.bluetooth);
      await tester.pump(const Duration(seconds: 4)); // finds nothing
      expect(find.text(l10n.bluetoothNothingFound), findsOneWidget);
      await shot('16i-bluetooth-nothing-found');
      backend.bluetoothFound = _longBluetooth().bluetoothFound;
      await _press(tester, LogicalKeyboardKey.keyY);
      await tester.pump(const Duration(milliseconds: 400));
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 400));
      await _press(tester, LogicalKeyboardKey.arrowDown); // paired elsewhere
      await shot('16j-bluetooth-long-names');
      await _press(tester, LogicalKeyboardKey.arrowUp);
      await _press(tester, LogicalKeyboardKey.keyX);
      await shot('16k-bluetooth-forget-long');
      await _press(tester, LogicalKeyboardKey.escape);
      await _end(tester, backend);
    });

    testWidgets('$tag: Bluetooth unavailable lays out', (tester) async {
      final backend = _bluetooth()
        ..bluetoothInfo = const BluetoothInfo(enabled: true);
      final key = await _start(tester, backend, look, language);
      await _openParent(tester, Routes.bluetooth);
      expect(find.text(l10n.bluetoothUnavailable), findsOneWidget);
      await _shot(tester, key, look, language, '16l-bluetooth-unavailable');
      await _end(tester, backend);
    });

    testWidgets('$tag: Software update lays out', (tester) async {
      final backend = FakeBackend()
        ..parentPinValue = '1234'
        ..updateCheckTime = const Duration(milliseconds: 200);
      final key = await _start(tester, backend, look, language);
      Future<void> shot(String name) =>
          _shot(tester, key, look, language, name);
      // What the service would say next.
      Future<void> show(
        UpdatePhase phase, {
        double? progress,
        UpdateStep? step,
        UpdateError? error,
        UpdateNotice? notice,
        String notes = '',
      }) async {
        backend.tellUpdate(
          UpdateInfo(
            phase: phase,
            version: '0.1.0+77',
            available: AvailableUpdate(
              version: '0.2.0+124',
              size: 187000000,
              notes: notes,
            ),
            progress: progress,
            step: step,
            error: error,
            notice: notice,
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
      }

      await _openParent(tester, Routes.update);
      await tester.pump(const Duration(milliseconds: 400)); // it looked
      await show(UpdatePhase.checking);
      expect(find.text(l10n.updateChecking), findsOneWidget);
      await shot('17-update-checking');
      await show(UpdatePhase.available, notes: backend.updateFound!.notes);
      expect(find.text(l10n.updateAvailable('0.2.0 (124)')), findsOneWidget);
      await shot('17a-update-available');
      await _press(tester, LogicalKeyboardKey.enter);
      expect(find.text(l10n.updateConfirmNote), findsOneWidget);
      await shot('17b-update-confirm');
      await _press(tester, LogicalKeyboardKey.escape);
      await show(
        UpdatePhase.available,
        notes: List.filled(
          12,
          'A long line about what is new in it.',
        ).join('\n'),
      );
      await shot('17c-update-long-notes');
      await show(UpdatePhase.downloading, progress: 0.42);
      expect(find.text(l10n.updateDownloading('42 %')), findsOneWidget);
      await shot('17d-update-downloading');
      await show(UpdatePhase.needsSetup);
      await shot('17g-update-needs-setup');
      for (final error in UpdateError.values) {
        await show(UpdatePhase.failed, error: error);
        await shot('17h-update-failed-${error.name}');
      }
      await show(UpdatePhase.upToDate);
      expect(find.text(l10n.updateUpToDate), findsOneWidget);
      await shot('17i-update-up-to-date');
      // The install has its own screen, over this one: what the updater
      // does with which version, and how far the whole install is.
      const version = '0.2.0 (124)';
      for (final (name, phase, step, progress, headline) in [
        (
          'copy',
          UpdatePhase.verifying,
          UpdateStep.copy,
          0.05,
          l10n.updateStepCopy(version),
        ),
        (
          'unpack',
          UpdatePhase.installing,
          UpdateStep.unpack,
          0.3,
          l10n.updateStepInstall(version),
        ),
        (
          'link',
          UpdatePhase.installing,
          UpdateStep.link,
          0.6,
          l10n.updateStepInstall(version),
        ),
        (
          'restart',
          UpdatePhase.restarting,
          UpdateStep.restart,
          0.69,
          l10n.updateStepRestart(version),
        ),
        (
          'check',
          UpdatePhase.restarting,
          UpdateStep.check,
          0.9,
          l10n.updateStepCheck(version),
        ),
      ]) {
        await show(phase, step: step, progress: progress);
        expect(find.byType(UpdatingScreen), findsOneWidget);
        expect(find.text(headline), findsOneWidget);
        expect(find.textContaining(l10n.updateDontSwitchOff), findsOneWidget);
        await shot('17e-update-installing-$name');
      }
      await show(UpdatePhase.restarting, step: UpdateStep.rollback);
      expect(find.text(l10n.updateStepRollback(version)), findsOneWidget);
      await shot('17f-update-going-back');
      // An updater from before it said how far it is.
      await show(UpdatePhase.installing);
      expect(find.textContaining(l10n.updateTakes), findsOneWidget);
      await shot('17e-update-installing-old-updater');

      // How it ended stays until A.
      await show(
        UpdatePhase.idle,
        notice: const UpdateNotice(
          result: UpdateResult.done,
          version: '0.2.0+124',
        ),
      );
      expect(find.text(l10n.updateDone(version)), findsOneWidget);
      await shot('17j-update-done');
      await tester.pump(const Duration(seconds: 30));
      expect(find.text(l10n.updateDone(version)), findsOneWidget);
      await show(
        UpdatePhase.idle,
        notice: const UpdateNotice(
          result: UpdateResult.rolledBack,
          version: '0.2.0+124',
          error: UpdateError.unhealthy,
        ),
      );
      await shot('17k-update-rolled-back');
      for (final error in UpdateError.values) {
        await show(
          UpdatePhase.idle,
          notice: UpdateNotice(
            result: UpdateResult.failed,
            version: '0.2.0+124',
            error: error,
          ),
        );
        await shot('17l-update-not-installed-${error.name}');
      }
      await _press(tester, LogicalKeyboardKey.enter);
      expect(find.byType(UpdatingScreen), findsNothing);
      await _end(tester, backend);
    });

    testWidgets('$tag: the splash of an update restarting', (tester) async {
      final backend = FakeBackend();
      tester.view.physicalSize = const Size(640, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(backend.dispose);
      final key = GlobalKey();
      for (final (name, progress) in [('check', 0.8), ('old-updater', null)]) {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: ProviderScope(
              key: ValueKey(name),
              overrides: [
                playerBackendProvider.overrideWithValue(backend),
                splashLookProvider.overrideWithValue(look),
                // The splash stays.
                splashMinTimeProvider.overrideWithValue(
                  const Duration(seconds: 5),
                ),
                updaterStatusFileProvider.overrideWithValue(
                  () => {'state': 'restarting', 'progress': ?progress},
                ),
              ],
              child: const GpiApp(),
            ),
          ),
        );
        await tester.runAsync(
          () => precacheImage(
            AssetImage(splashAsset(look)),
            tester.element(find.byType(SplashScreen)),
          ),
        );
        await tester.pump(const Duration(milliseconds: 800));
        expect(find.byKey(const ValueKey('splash-updating')), findsOneWidget);
        expect(tester.takeException(), isNull);
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          final dir = Directory('build/screens/themes/${language.code}');
          await dir.create(recursive: true);
          await File('${dir.path}/${look.id}-17n-update-splash-$name.png')
              .writeAsBytes(png!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('$tag: a cast album with long names is cut', (tester) async {
      final backend = _LongNames();
      await _start(tester, backend, look, language);
      const long =
          'The Extraordinarily Long Collected Works of a Band With '
          'a Name That Never Quite Seems to End';
      backend.castFromPhone(
        const SpotifyPlaying(
          uri: 'spotify:album:long',
          title: long,
          saveable: true,
          artist: '$long and Their Many Friends',
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await _press(tester, LogicalKeyboardKey.keyX);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull, reason: 'now playing');
      await _press(tester, LogicalKeyboardKey.keyY);
      expect(tester.takeException(), isNull, reason: 'shelf');
      await _press(tester, LogicalKeyboardKey.enter);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(seconds: 3)); // the row scrolls
      expect(tester.takeException(), isNull, reason: 'series');
      await _end(tester, backend);
    });

    testWidgets('$tag: long names are cut, not spilled', (tester) async {
      final backend = _LongNames();
      await _start(tester, backend, look, language);
      Future<void> check(String where) async {
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: where);
      }

      await _press(tester, LogicalKeyboardKey.enter); // Stories
      await check('shelf');
      await _press(tester, LogicalKeyboardKey.enter); // the series
      await check('series');
      await _press(tester, LogicalKeyboardKey.enter); // its page
      await check('page');
      await _press(tester, LogicalKeyboardKey.enter); // play
      await tester.pump(const Duration(seconds: 1));
      await check('now playing');
      await _press(tester, LogicalKeyboardKey.home); // Stories
      await _press(tester, LogicalKeyboardKey.escape);
      await _press(tester, LogicalKeyboardKey.arrowRight); // Music
      await _press(tester, LogicalKeyboardKey.enter);
      await _press(tester, LogicalKeyboardKey.enter); // the album's songs
      await check('songs');
      expect(find.textContaining('Song 1: In Which'), findsOneWidget);
      await _end(tester, backend);
    });

    testWidgets('$tag: the first-start setup lays out', (tester) async {
      final backend = FakeBackend()..setupIsDone = false;
      final key = await _start(tester, backend, look, language);
      Future<void> shot(String name) =>
          _shot(tester, key, look, language, name);
      expect(find.text(l10n.welcomeLanguage), findsOneWidget);
      await shot('w1-language');
      await _press(tester, LogicalKeyboardKey.enter);
      expect(find.text(l10n.welcomeLookNote), findsOneWidget);
      await shot('w2-look');
      await _press(tester, LogicalKeyboardKey.enter);
      expect(find.text(l10n.chooseParentPin), findsOneWidget);
      for (var i = 0; i < 8; i++) {
        await _press(tester, LogicalKeyboardKey.enter); // 0000, twice
      }
      expect(find.text(l10n.chooseOtherNetwork), findsOneWidget);
      await shot('w4-wifi-connected');
      unawaited(backend.setWifiEnabled(false));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.text(l10n.welcomeWifi), findsOneWidget);
      await shot('w4-wifi');
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await _press(tester, LogicalKeyboardKey.enter); // skip
      expect(find.text(l10n.timeZoneNote), findsOneWidget);
      await shot('w5-time-zone');
      await _press(tester, LogicalKeyboardKey.enter);
      expect(find.text(l10n.welcomeDone), findsOneWidget);
      await shot('w6-done');
      await _press(tester, LogicalKeyboardKey.enter); // on to the home screen
      expect(find.text(l10n.welcomeDone), findsNothing);
      expect(backend.setupIsDone, isTrue);
      await _end(tester, backend);
    });
  }
}
