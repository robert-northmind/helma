// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get stories => 'Stories';

  @override
  String get music => 'Music';

  @override
  String get settings => 'Settings';

  @override
  String get manageLibrary => 'Manage library';

  @override
  String get theme => 'Theme';

  @override
  String get language => 'Language';

  @override
  String get wifi => 'Wi-Fi';

  @override
  String get bluetooth => 'Bluetooth';

  @override
  String get softwareUpdate => 'Software update';

  @override
  String get parentMode => 'Parent mode';

  @override
  String get later => 'Later';

  @override
  String get lookPocket => 'Pocket';

  @override
  String get lookPictureBook => 'Picture book';

  @override
  String get lookCassette => 'Cassette';

  @override
  String get noStoriesYet => 'No stories yet';

  @override
  String get noMusicYet => 'No music yet';

  @override
  String get addSome => 'Add some:';

  @override
  String get nothingPlayedYet => 'Nothing played yet';

  @override
  String get ready => 'Ready';

  @override
  String get continuePlaying => 'Continue';

  @override
  String get startFromBeginning => 'Start from the beginning';

  @override
  String get nowPlaying => 'Now playing';

  @override
  String get paused => 'Paused';

  @override
  String get songsUnreadable => 'The songs could not be read';

  @override
  String get somethingWentWrong =>
      'Something went wrong. Try again in a moment.';

  @override
  String get connectWifi => 'Connect the GPi to Wi-Fi to manage the library';

  @override
  String get newCode => 'New code';

  @override
  String get back => 'Back';

  @override
  String get scanWithPhone => 'Scan with a phone';

  @override
  String get sameWifiNote =>
      'The phone or computer must be on the same Wi-Fi as the GPi. There you add, rename, move and delete stories and music.';

  @override
  String get qrCode => 'QR code';

  @override
  String songCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs',
      one: '1 song',
    );
    return '$_temp0';
  }

  @override
  String chapterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return '$_temp0';
  }

  @override
  String albumCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count albums',
      one: '1 album',
    );
    return '$_temp0';
  }

  @override
  String storyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stories',
      one: '1 story',
    );
    return '$_temp0';
  }

  @override
  String resumeAt(String time) {
    return 'at $time';
  }

  @override
  String trackOf(int index, int total) {
    return '$index of $total';
  }

  @override
  String lengthOf(String time) {
    return 'of $time';
  }

  @override
  String orOpenOnComputer(String address) {
    return 'or open $address on a computer';
  }

  @override
  String code(String code) {
    return 'Code: $code';
  }
}
