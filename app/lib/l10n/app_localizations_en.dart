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
  String get connectWifi => 'Connect Helma to Wi-Fi to manage the library';

  @override
  String get newCode => 'New code';

  @override
  String get back => 'Back';

  @override
  String get scanWithPhone => 'Scan with a phone';

  @override
  String get sameWifiNote =>
      'The phone or computer must be on the same Wi-Fi as Helma. There you add, rename, move and delete stories and music.';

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
      'Helma goes offline until it joins another network.';

  @override
  String get forgetForgetNote => 'To join it again, it has to be added again.';

  @override
  String get enterpriseNote => 'Helma can\'t join this kind of network.';

  @override
  String get turnWifiOnFirst => 'Turn Wi-Fi on first.';

  @override
  String get only24GhzNote => 'Helma sees only 2.4 GHz networks.';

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
  String get addSameWifiNote => 'The phone must be on the same Wi-Fi as Helma.';

  @override
  String get waitingForPassword => 'Waiting for the password…';

  @override
  String get passwordDidntWork =>
      'That password didn\'t work. Try again on the phone.';

  @override
  String get addNotFound =>
      'Helma can\'t find the network any more. It sees only 2.4 GHz networks.';

  @override
  String get addFailed => 'Couldn\'t join it. Try again on the phone.';

  @override
  String get addNeedsWifi =>
      'Helma isn\'t on Wi-Fi. Y starts its own Wi-Fi for the phone.';

  @override
  String get cantAddNetwork => 'This network can\'t be added right now.';

  @override
  String get hotspot => 'Helma\'s own Wi-Fi';

  @override
  String get hotspotIsOn => 'Helma\'s own Wi-Fi is on';

  @override
  String get joinGpiWifi => 'Connect your phone to Helma';

  @override
  String hotspotNetwork(String name) {
    return 'Network: $name';
  }

  @override
  String hotspotPassword(String password) {
    return 'Password: $password';
  }

  @override
  String get scanAgain => 'Now scan this new code';

  @override
  String get otherStep => 'Other step';

  @override
  String get useGpiWifi => 'Helma\'s Wi-Fi';

  @override
  String get useSameWifi => 'Same Wi-Fi';

  @override
  String get startingHotspot => 'Starting Helma\'s Wi-Fi…';

  @override
  String get hotspotFailed =>
      'Helma couldn\'t start its own Wi-Fi. Y tries again.';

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
  String get timerLock => 'Lock Helma';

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
  String get soundOnGpi => 'Sound plays on Helma';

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
      'The sound goes back to Helma. To use it again, pair it again.';

  @override
  String get bluetoothVolumeNote =>
      'A Bluetooth device is playing, so the Bluetooth max applies.';

  @override
  String updateInstalled(String version) {
    return 'Installed version: $version';
  }

  @override
  String get updateChecking => 'Looking for a new version…';

  @override
  String get updateUpToDate => 'Helma is up to date.';

  @override
  String updateAvailable(String version) {
    return 'Version $version is available.';
  }

  @override
  String updateSize(String size) {
    return 'Download: $size';
  }

  @override
  String get updateInstall => 'Install';

  @override
  String get updateCheck => 'Look again';

  @override
  String updateConfirm(String version) {
    return 'Install version $version?';
  }

  @override
  String get updateConfirmNote =>
      'Helma restarts, and what plays stops. Don\'t switch it off until it is back.';

  @override
  String updateDownloading(String percent) {
    return 'Downloading… $percent';
  }

  @override
  String updateStepCopy(String version) {
    return 'Checking version $version…';
  }

  @override
  String updateStepInstall(String version) {
    return 'Installing version $version…';
  }

  @override
  String updateStepRestart(String version) {
    return 'Restarting with version $version…';
  }

  @override
  String updateStepCheck(String version) {
    return 'Checking that version $version works…';
  }

  @override
  String updateStepRollback(String version) {
    return 'Version $version didn\'t start. Going back to the version from before…';
  }

  @override
  String get updateTakes => 'This takes about 3 minutes.';

  @override
  String updateTimeLeft(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'About $minutes minutes left.',
      one: 'About 1 minute left.',
    );
    return '$_temp0';
  }

  @override
  String get updateAlmostDone => 'Almost done.';

  @override
  String get updateDontSwitchOff => 'Don\'t switch Helma off.';

  @override
  String updateDone(String version) {
    return 'Helma now has version $version.';
  }

  @override
  String updateRolledBack(String version) {
    return 'Version $version didn\'t start properly. Helma runs the version from before.';
  }

  @override
  String get updateFailed => 'The update wasn\'t installed.';

  @override
  String updateNeedsSetup(String version) {
    return 'Version $version can\'t be installed from here. Helma has to be set up from a computer again first.';
  }

  @override
  String get updateOffline =>
      'No internet. Connect Helma to Wi-Fi and try again.';

  @override
  String get updateUnreachable => 'Helma couldn\'t get the list of versions.';

  @override
  String get updateSignature =>
      'The new version isn\'t signed with a key Helma trusts, so it wasn\'t installed.';

  @override
  String get updatePower =>
      'The battery is too low. Charge Helma and try again.';

  @override
  String get updateDisk =>
      'No space left for the update. Remove a few stories or some music first.';

  @override
  String get updateChecksum => 'The download was damaged. Try again.';

  @override
  String get updateSetupFirst =>
      'Updates aren\'t set up on this Helma. It has to be set up from a computer again.';

  @override
  String get updateInterrupted =>
      'Helma was switched off during the update. Nothing was changed.';

  @override
  String get joinGpiWifiNote =>
      'This only links the phone to Helma. Your Wi-Fi password comes in step 2.';

  @override
  String get phoneJoined => 'Phone connected';

  @override
  String get waitingForPhone => 'Waiting for the phone…';

  @override
  String stepOf(int step, int total) {
    return 'Step $step of $total';
  }

  @override
  String get welcomeTitle => 'Welcome to Helma';

  @override
  String get welcomeLanguage => 'Choose your language';

  @override
  String get welcomeLook => 'Pick a look';

  @override
  String get welcomeLookNote => 'Kids can change it under Settings.';

  @override
  String get welcomeWifi =>
      'Helma uses Wi-Fi to get music from your phone, for updates and for Spotify. What is on the shelves plays without it.';

  @override
  String get chooseNetwork => 'Choose a network';

  @override
  String get skipForNow => 'Skip for now';

  @override
  String get timeZone => 'Time zone';

  @override
  String get timeZoneNote => 'Pick a city that has your time.';

  @override
  String get welcomeDone => 'All set!';

  @override
  String welcomeDoneNote(
    String settings,
    String parentMode,
    String manageLibrary,
  ) {
    return 'The shelves are still empty. Add stories and music under $settings > $parentMode > $manageLibrary.';
  }

  @override
  String get start => 'Start';

  @override
  String get jump => 'Jump';

  @override
  String get chooseOtherNetwork => 'Choose another network';
}
