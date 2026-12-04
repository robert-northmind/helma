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
  String get learn => 'Learn';

  @override
  String get hearAgain => 'Hear again';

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
  String get startingToPlay => 'Loading';

  @override
  String get maxVolume => 'Max volume';

  @override
  String get volumeInUse => 'In use';

  @override
  String get speaker => 'Speaker';

  @override
  String get headphones => 'Headphones';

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

  @override
  String get screenTimeout => 'Screen timeout';

  @override
  String get never => 'Never';

  @override
  String secondsShort(int seconds) {
    return '$seconds sec';
  }

  @override
  String minutesShort(int minutes) {
    return '$minutes min';
  }

  @override
  String get deviceInfo => 'Device info';

  @override
  String get freeSpace => 'Free space';

  @override
  String get freeMemory => 'Free memory';

  @override
  String amountOf(String free, String total) {
    return '$free of $total';
  }

  @override
  String get temperature => 'Temperature';

  @override
  String get power => 'Power';

  @override
  String get powerOk => 'Good';

  @override
  String get powerLow => 'Weak';

  @override
  String get powerWasLow => 'Weak since start';

  @override
  String get notConnected => 'Not connected';

  @override
  String get ipAddress => 'IP address';

  @override
  String get library => 'Library';

  @override
  String get runningFor => 'Running for';

  @override
  String uptimeDays(int days, int hours) {
    return '$days d $hours h';
  }

  @override
  String uptimeHours(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String uptimeMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get version => 'Version';

  @override
  String get enterParentPin => 'Enter the parent PIN';

  @override
  String get chooseParentPin => 'Choose a parent PIN';

  @override
  String get chooseParentPinNote =>
      'Four digits that open Parent mode. Keep them from the kids.';

  @override
  String get newParentPin => 'Choose a new PIN';

  @override
  String get repeatPin => 'Enter it again';

  @override
  String get wrongPin => 'Wrong PIN';

  @override
  String get pinsDontMatch => 'The two didn\'t match. Choose again.';

  @override
  String pinWait(int seconds) {
    return 'Too many tries. Wait $seconds s.';
  }

  @override
  String get changePin => 'Change PIN';

  @override
  String get next => 'Next';

  @override
  String get ok => 'OK';

  @override
  String get on => 'On';

  @override
  String get off => 'Off';

  @override
  String get savedNetworks => 'Saved networks';

  @override
  String get otherNetworks => 'Other networks nearby';

  @override
  String get connected => 'Connected';

  @override
  String get connecting => 'Connecting…';

  @override
  String get notInRange => 'Not in range';

  @override
  String get checkPassword => 'Check the password';

  @override
  String get networkNotFound => 'Not found';

  @override
  String get couldNotConnect => 'Couldn\'t connect';

  @override
  String get openNetwork => 'Open';

  @override
  String get needsPassword => 'Password';

  @override
  String get notSupported => 'Not supported';

  @override
  String wifiConnectedTo(String name) {
    return 'Connected to $name';
  }

  @override
  String wifiConnectingTo(String name) {
    return 'Connecting to $name…';
  }

  @override
  String get wifiIsOff => 'Wi-Fi is off';

  @override
  String get wifiUnavailable => 'Wi-Fi isn\'t available right now';

  @override
  String get connect => 'Connect';

  @override
  String get switchOnOff => 'On/Off';

  @override
  String get forget => 'Forget';

  @override
  String get search => 'Search';

  @override
  String get cancel => 'Cancel';

  @override
  String forgetNetwork(String name) {
    return 'Forget $name?';
  }

  @override
  String get forgetCurrentNote =>
      'The GPi goes offline until it joins another network.';

  @override
  String get forgetForgetNote => 'To join it again, it has to be added again.';

  @override
  String get enterpriseNote => 'The GPi can\'t join this kind of network.';

  @override
  String get turnWifiOnFirst => 'Turn Wi-Fi on first.';

  @override
  String get only24GhzNote => 'The GPi sees only 2.4 GHz networks.';

  @override
  String get addNetwork => 'Add network';

  @override
  String typePasswordThere(String name) {
    return 'Then type the password for $name there.';
  }

  @override
  String orOpenAddress(String address) {
    return 'or open $address';
  }

  @override
  String get addSameWifiNote =>
      'The phone must be on the same Wi-Fi as the GPi.';

  @override
  String get waitingForPassword => 'Waiting for the password…';

  @override
  String get passwordDidntWork =>
      'That password didn\'t work. Try again on the phone.';

  @override
  String get addNotFound =>
      'The GPi can\'t find the network any more. It sees only 2.4 GHz networks.';

  @override
  String get addFailed => 'Couldn\'t join it. Try again on the phone.';

  @override
  String get addNeedsWifi =>
      'The GPi isn\'t on Wi-Fi. Y starts its own Wi-Fi for the phone.';

  @override
  String get cantAddNetwork => 'This network can\'t be added right now.';

  @override
  String get hotspot => 'GPi\'s own Wi-Fi';

  @override
  String get hotspotIsOn => 'The GPi\'s own Wi-Fi is on';

  @override
  String get joinGpiWifi => '1. Scan to join the GPi\'s Wi-Fi';

  @override
  String hotspotNetwork(String name) {
    return 'Network: $name';
  }

  @override
  String hotspotPassword(String password) {
    return 'Password: $password';
  }

  @override
  String get scanAgain => '2. Scan again';

  @override
  String get otherStep => 'Other step';

  @override
  String get useGpiWifi => 'GPi\'s Wi-Fi';

  @override
  String get useSameWifi => 'Same Wi-Fi';

  @override
  String get startingHotspot => 'Starting the GPi\'s Wi-Fi…';

  @override
  String get hotspotFailed =>
      'The GPi couldn\'t start its own Wi-Fi. Y tries again.';

  @override
  String get hotspotTimeNote => 'The GPi\'s Wi-Fi closes after 10 minutes.';

  @override
  String get save => 'Save';

  @override
  String get saveWhere => 'Where does it go?';

  @override
  String get saveWhichSeries => 'In a series?';

  @override
  String get noSeries => 'No series';

  @override
  String newSeries(String name) {
    return 'New series: $name';
  }

  @override
  String get saving => 'Saving…';

  @override
  String get savingNote =>
      'This takes a few seconds. The music stops for a moment.';

  @override
  String get saveFailed => 'That didn\'t work. Try again.';

  @override
  String get spotifyUnavailable => 'Spotify isn\'t available right now.';

  @override
  String get spotifyStopped => 'Spotify isn\'t playing any more.';

  @override
  String get tryAgain => 'Try again';

  @override
  String learnCounts(int known, int practising) {
    return '$known known, $practising practising';
  }

  @override
  String get learnNotPlayed => 'Not played yet';

  @override
  String get learnTryTogether => 'Try together';

  @override
  String get learnTipClock =>
      'Ask what time it is on a real clock when something happens: dinner, bedtime.';

  @override
  String get learnTipCount =>
      'Count things together: stairs, plates, toy cars. Ask which pile has more.';

  @override
  String get learnTipLetters =>
      'Ask what sound a word starts with: Mama, Sonne, Ball.';

  @override
  String get learnTipTogether =>
      'Sitting with your child while they play helps more than anything in the games.';

  @override
  String get spotifyNeedsWifi => 'Spotify needs Wi-Fi.';

  @override
  String get spotifyCantPlay => 'Spotify can\'t play right now.';

  @override
  String get timer => 'Timer';

  @override
  String get timerLength => 'Length';

  @override
  String get timerWhenUp => 'When time is up';

  @override
  String get timerAlarm => 'Play a sound';

  @override
  String get timerLock => 'Lock the GPi';

  @override
  String get timerStart => 'Start';

  @override
  String get timerStartAgain => 'Start again';

  @override
  String get timerCancel => 'Cancel timer';

  @override
  String get timeUp => 'Time\'s up!';

  @override
  String get timeUpPress => 'Press any button';

  @override
  String get timeUpLocked => 'A grown-up can unlock it';

  @override
  String get unlock => 'Unlock';

  @override
  String timerLeft(String left) {
    return '$left left';
  }

  @override
  String moreMinutes(int minutes) {
    return '$minutes more minutes';
  }

  @override
  String get bluetoothIsOff => 'Bluetooth is off';

  @override
  String get bluetoothUnavailable => 'Bluetooth isn\'t available right now';

  @override
  String get bluetoothOffNote =>
      'Turn it on to play through wireless headphones or a speaker.';

  @override
  String soundOnDevice(String name) {
    return 'Sound plays on $name';
  }

  @override
  String get soundOnGpi => 'Sound plays on the GPi';

  @override
  String get myDevices => 'My devices';

  @override
  String get nearbyDevices => 'Nearby';

  @override
  String get playingHere => 'Playing here';

  @override
  String get pairing => 'Pairing…';

  @override
  String get disconnecting => 'Disconnecting…';

  @override
  String get searching => 'Searching…';

  @override
  String get bluetoothNothingFound =>
      'Put your headphones or speaker in pairing mode. Y searches again.';

  @override
  String get btNotFound => 'Not found';

  @override
  String get btPairingMode => 'Didn\'t pair';

  @override
  String get btPairedElsewhere => 'Needs pairing again';

  @override
  String get btNotAudio => 'Doesn\'t play sound';

  @override
  String get btNotFoundNote => 'Not found. Is it switched on and close by?';

  @override
  String get btPairingModeNote => 'Put it in pairing mode and try again.';

  @override
  String get btPairedElsewhereNote =>
      'It was paired with something else since. Forget it, then pair it again.';

  @override
  String get btNotAudioNote => 'This device doesn\'t play sound.';

  @override
  String get btFailedNote =>
      'Couldn\'t connect. Try again, or switch it off and on.';

  @override
  String get turnBluetoothOnFirst => 'Turn Bluetooth on first.';

  @override
  String get pair => 'Pair';

  @override
  String get disconnect => 'Disconnect';

  @override
  String forgetDevice(String name) {
    return 'Forget $name?';
  }

  @override
  String get forgetDeviceNote =>
      'To use it again, put it in pairing mode and pair it here.';

  @override
  String get forgetPlayingNote =>
      'The sound goes back to the GPi. To use it again, pair it again.';

  @override
  String get bluetoothVolumeNote =>
      'A Bluetooth device is playing, so the Bluetooth max applies.';
}
