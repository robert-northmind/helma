// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get stories => 'Geschichten';

  @override
  String get music => 'Musik';

  @override
  String get settings => 'Einstellungen';

  @override
  String get manageLibrary => 'Mediathek verwalten';

  @override
  String get theme => 'Design';

  @override
  String get language => 'Sprache';

  @override
  String get wifi => 'WLAN';

  @override
  String get bluetooth => 'Bluetooth';

  @override
  String get softwareUpdate => 'Software-Update';

  @override
  String get parentMode => 'Elternmodus';

  @override
  String get later => 'Später';

  @override
  String get lookPocket => 'Pocket';

  @override
  String get lookPictureBook => 'Bilderbuch';

  @override
  String get lookCassette => 'Kassette';

  @override
  String get noStoriesYet => 'Noch keine Geschichten';

  @override
  String get noMusicYet => 'Noch keine Musik';

  @override
  String get addSome => 'Hinzufügen:';

  @override
  String get nothingPlayedYet => 'Noch nichts gespielt';

  @override
  String get ready => 'Bereit';

  @override
  String get continuePlaying => 'Weiter';

  @override
  String get startFromBeginning => 'Von vorne anfangen';

  @override
  String get nowPlaying => 'Läuft gerade';

  @override
  String get paused => 'Pausiert';

  @override
  String get songsUnreadable => 'Die Lieder konnten nicht geladen werden';

  @override
  String get somethingWentWrong =>
      'Etwas ist schiefgelaufen. Versuch es gleich noch mal.';

  @override
  String get connectWifi =>
      'Verbinde den GPi mit dem WLAN, um die Mediathek zu verwalten';

  @override
  String get newCode => 'Neuer Code';

  @override
  String get back => 'Zurück';

  @override
  String get scanWithPhone => 'Mit dem Handy scannen';

  @override
  String get sameWifiNote =>
      'Handy oder Computer müssen im selben WLAN wie der GPi sein. Dort kannst du Geschichten und Musik hinzufügen, umbenennen, verschieben und löschen.';

  @override
  String get qrCode => 'QR-Code';

  @override
  String songCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Lieder',
      one: '1 Lied',
    );
    return '$_temp0';
  }

  @override
  String chapterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Kapitel',
      one: '1 Kapitel',
    );
    return '$_temp0';
  }

  @override
  String albumCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Alben',
      one: '1 Album',
    );
    return '$_temp0';
  }

  @override
  String storyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Geschichten',
      one: '1 Geschichte',
    );
    return '$_temp0';
  }

  @override
  String resumeAt(String time) {
    return 'ab $time';
  }

  @override
  String trackOf(int index, int total) {
    return '$index von $total';
  }

  @override
  String lengthOf(String time) {
    return 'von $time';
  }

  @override
  String orOpenOnComputer(String address) {
    return 'oder öffne $address am Computer';
  }

  @override
  String code(String code) {
    return 'Code: $code';
  }
}
