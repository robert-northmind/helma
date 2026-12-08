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
  String get learn => 'Lernen';

  @override
  String get hearAgain => 'Nochmal hören';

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
  String get startingToPlay => 'Lädt';

  @override
  String get maxVolume => 'Max. Lautstärke';

  @override
  String get volumeInUse => 'In Gebrauch';

  @override
  String get speaker => 'Lautsprecher';

  @override
  String get headphones => 'Kopfhörer';

  @override
  String get songsUnreadable => 'Die Lieder konnten nicht geladen werden';

  @override
  String get somethingWentWrong =>
      'Etwas ist schiefgelaufen. Versuch es gleich noch mal.';

  @override
  String get connectWifi =>
      'Verbinde Helma mit dem WLAN, um die Mediathek zu verwalten';

  @override
  String get newCode => 'Neuer Code';

  @override
  String get back => 'Zurück';

  @override
  String get scanWithPhone => 'Mit dem Handy scannen';

  @override
  String get sameWifiNote =>
      'Handy oder Computer müssen im selben WLAN wie Helma sein. Dort kannst du Geschichten und Musik hinzufügen, umbenennen, verschieben und löschen.';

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

  @override
  String get screenTimeout => 'Bildschirm aus';

  @override
  String get never => 'Nie';

  @override
  String secondsShort(int seconds) {
    return '$seconds Sek.';
  }

  @override
  String minutesShort(int minutes) {
    return '$minutes Min.';
  }

  @override
  String get deviceInfo => 'Geräteinfo';

  @override
  String get freeSpace => 'Freier Speicherplatz';

  @override
  String get freeMemory => 'Freier RAM';

  @override
  String amountOf(String free, String total) {
    return '$free von $total';
  }

  @override
  String get temperature => 'Temperatur';

  @override
  String get power => 'Stromversorgung';

  @override
  String get powerOk => 'Gut';

  @override
  String get powerLow => 'Zu schwach';

  @override
  String get powerWasLow => 'Seit Start zu schwach';

  @override
  String get notConnected => 'Nicht verbunden';

  @override
  String get ipAddress => 'IP-Adresse';

  @override
  String get library => 'Mediathek';

  @override
  String get runningFor => 'Läuft seit';

  @override
  String uptimeDays(int days, int hours) {
    return '$days Tg. $hours Std.';
  }

  @override
  String uptimeHours(int hours, int minutes) {
    return '$hours Std. $minutes Min.';
  }

  @override
  String uptimeMinutes(int minutes) {
    return '$minutes Min.';
  }

  @override
  String get version => 'Version';

  @override
  String get enterParentPin => 'Eltern-PIN eingeben';

  @override
  String get chooseParentPin => 'Eltern-PIN festlegen';

  @override
  String get chooseParentPinNote =>
      'Vier Ziffern, die den Elternmodus öffnen. Nicht den Kindern verraten.';

  @override
  String get newParentPin => 'Neue PIN festlegen';

  @override
  String get repeatPin => 'Noch einmal eingeben';

  @override
  String get wrongPin => 'Falsche PIN';

  @override
  String get pinsDontMatch =>
      'Die beiden stimmen nicht überein. Noch einmal festlegen.';

  @override
  String pinWait(int seconds) {
    return 'Zu viele Versuche. $seconds s warten.';
  }

  @override
  String get changePin => 'PIN ändern';

  @override
  String get next => 'Weiter';

  @override
  String get ok => 'OK';

  @override
  String get on => 'An';

  @override
  String get off => 'Aus';

  @override
  String get savedNetworks => 'Gespeicherte Netzwerke';

  @override
  String get otherNetworks => 'Andere Netzwerke in der Nähe';

  @override
  String get connected => 'Verbunden';

  @override
  String get connecting => 'Verbinde…';

  @override
  String get notInRange => 'Nicht in Reichweite';

  @override
  String get checkPassword => 'Passwort prüfen';

  @override
  String get networkNotFound => 'Nicht gefunden';

  @override
  String get couldNotConnect => 'Verbindung fehlgeschlagen';

  @override
  String get openNetwork => 'Offen';

  @override
  String get needsPassword => 'Passwort';

  @override
  String get notSupported => 'Nicht unterstützt';

  @override
  String wifiConnectedTo(String name) {
    return 'Verbunden mit $name';
  }

  @override
  String wifiConnectingTo(String name) {
    return 'Verbinde mit $name…';
  }

  @override
  String get wifiIsOff => 'WLAN ist aus';

  @override
  String get wifiUnavailable => 'WLAN ist gerade nicht verfügbar';

  @override
  String get connect => 'Verbinden';

  @override
  String get switchOnOff => 'An/Aus';

  @override
  String get forget => 'Entfernen';

  @override
  String get search => 'Suchen';

  @override
  String get cancel => 'Abbrechen';

  @override
  String forgetNetwork(String name) {
    return '$name entfernen?';
  }

  @override
  String get forgetCurrentNote =>
      'Helma ist offline, bis sie sich mit einem anderen Netzwerk verbindet.';

  @override
  String get forgetForgetNote =>
      'Um es wieder zu nutzen, muss es neu hinzugefügt werden.';

  @override
  String get enterpriseNote =>
      'Helma kann sich mit dieser Art von Netzwerk nicht verbinden.';

  @override
  String get turnWifiOnFirst => 'Schalte zuerst WLAN ein.';

  @override
  String get only24GhzNote => 'Helma sieht nur 2,4-GHz-Netzwerke.';

  @override
  String get addNetwork => 'Netzwerk hinzufügen';

  @override
  String typePasswordThere(String name) {
    return 'Gib dort dann das Passwort für $name ein.';
  }

  @override
  String orOpenAddress(String address) {
    return 'oder öffne $address';
  }

  @override
  String get addSameWifiNote => 'Das Handy muss im selben WLAN wie Helma sein.';

  @override
  String get waitingForPassword => 'Warte auf das Passwort…';

  @override
  String get passwordDidntWork =>
      'Das Passwort hat nicht funktioniert. Versuch es auf dem Handy noch einmal.';

  @override
  String get addNotFound =>
      'Helma findet das Netzwerk nicht mehr. Sie sieht nur 2,4-GHz-Netzwerke.';

  @override
  String get addFailed =>
      'Das Verbinden hat nicht geklappt. Versuch es auf dem Handy noch einmal.';

  @override
  String get addNeedsWifi =>
      'Helma ist nicht im WLAN. Y startet ihr eigenes WLAN für das Handy.';

  @override
  String get cantAddNetwork =>
      'Dieses Netzwerk kann gerade nicht hinzugefügt werden.';

  @override
  String get hotspot => 'Eigenes WLAN';

  @override
  String get hotspotIsOn => 'Helmas eigenes WLAN ist an';

  @override
  String get joinGpiWifi => 'Verbinde dein Handy mit Helma';

  @override
  String hotspotNetwork(String name) {
    return 'Netzwerk: $name';
  }

  @override
  String hotspotPassword(String password) {
    return 'Passwort: $password';
  }

  @override
  String get scanAgain => 'Jetzt diesen neuen Code scannen';

  @override
  String get otherStep => 'Anderer Schritt';

  @override
  String get useGpiWifi => 'Helmas WLAN';

  @override
  String get useSameWifi => 'Gleiches WLAN';

  @override
  String get startingHotspot => 'Helmas WLAN startet…';

  @override
  String get hotspotFailed =>
      'Helma konnte ihr eigenes WLAN nicht starten. Y versucht es erneut.';

  @override
  String get save => 'Speichern';

  @override
  String get saveWhere => 'Wohin damit?';

  @override
  String get saveWhichSeries => 'In eine Serie?';

  @override
  String get noSeries => 'Keine Serie';

  @override
  String newSeries(String name) {
    return 'Neue Serie: $name';
  }

  @override
  String get saving => 'Wird gespeichert…';

  @override
  String get savingNote =>
      'Das dauert ein paar Sekunden. Die Musik ist kurz still.';

  @override
  String get saveFailed => 'Das hat nicht geklappt. Versuch es noch einmal.';

  @override
  String get spotifyUnavailable => 'Spotify ist gerade nicht verfügbar.';

  @override
  String get spotifyStopped => 'Spotify spielt nicht mehr.';

  @override
  String get tryAgain => 'Nochmal';

  @override
  String learnCounts(int known, int practising) {
    return '$known gekonnt, $practising in Übung';
  }

  @override
  String get learnNotPlayed => 'Noch nicht gespielt';

  @override
  String get learnTryTogether => 'Zusammen ausprobieren';

  @override
  String get learnTipClock =>
      'Auf einer echten Uhr fragen, wie spät es ist, wenn etwas passiert: Abendessen, Schlafenszeit.';

  @override
  String get learnTipCount =>
      'Zusammen zählen: Treppenstufen, Teller, Spielzeugautos. Fragen, wo mehr sind.';

  @override
  String get learnTipLetters =>
      'Fragen, mit welchem Laut ein Wort anfängt: Mama, Sonne, Ball.';

  @override
  String get learnTipTogether =>
      'Daneben sitzen, während das Kind spielt, hilft mehr als alles in den Spielen.';

  @override
  String get spotifyNeedsWifi => 'Spotify braucht WLAN.';

  @override
  String get spotifyCantPlay => 'Spotify kann gerade nicht spielen.';

  @override
  String get timer => 'Timer';

  @override
  String get timerLength => 'Dauer';

  @override
  String get timerWhenUp => 'Wenn die Zeit um ist';

  @override
  String get timerAlarm => 'Ton abspielen';

  @override
  String get timerLock => 'Helma sperren';

  @override
  String get timerStart => 'Starten';

  @override
  String get timerStartAgain => 'Neu starten';

  @override
  String get timerCancel => 'Timer abbrechen';

  @override
  String get timeUp => 'Die Zeit ist um!';

  @override
  String get timeUpPress => 'Drück eine Taste';

  @override
  String get timeUpLocked => 'Ein Erwachsener kann entsperren';

  @override
  String get unlock => 'Entsperren';

  @override
  String timerLeft(String left) {
    return 'noch $left';
  }

  @override
  String moreMinutes(int minutes) {
    return 'Noch $minutes Minuten';
  }

  @override
  String get bluetoothIsOff => 'Bluetooth ist aus';

  @override
  String get bluetoothUnavailable => 'Bluetooth ist gerade nicht verfügbar';

  @override
  String get bluetoothOffNote =>
      'Schalte Bluetooth ein, um mit kabellosen Kopfhörern oder einem Lautsprecher zu hören.';

  @override
  String soundOnDevice(String name) {
    return 'Ton läuft über $name';
  }

  @override
  String get soundOnGpi => 'Ton kommt von Helma';

  @override
  String get myDevices => 'Meine Geräte';

  @override
  String get nearbyDevices => 'In der Nähe';

  @override
  String get playingHere => 'Spielt hier';

  @override
  String get pairing => 'Kopple…';

  @override
  String get disconnecting => 'Trenne…';

  @override
  String get searching => 'Suche…';

  @override
  String get bluetoothNothingFound =>
      'Versetze Kopfhörer oder Lautsprecher in den Kopplungsmodus. Y sucht erneut.';

  @override
  String get btNotFound => 'Nicht gefunden';

  @override
  String get btPairingMode => 'Kopplung fehlgeschlagen';

  @override
  String get btPairedElsewhere => 'Neu koppeln';

  @override
  String get btNotAudio => 'Spielt keinen Ton';

  @override
  String get btNotFoundNote =>
      'Nicht gefunden. Ist es eingeschaltet und in der Nähe?';

  @override
  String get btPairingModeNote =>
      'Versetze es in den Kopplungsmodus und versuche es noch einmal.';

  @override
  String get btPairedElsewhereNote =>
      'Es wurde inzwischen mit etwas anderem gekoppelt. Entferne es und kopple es neu.';

  @override
  String get btNotAudioNote => 'Dieses Gerät spielt keinen Ton ab.';

  @override
  String get btFailedNote =>
      'Verbindung fehlgeschlagen. Versuche es noch einmal oder schalte es aus und wieder ein.';

  @override
  String get turnBluetoothOnFirst => 'Schalte zuerst Bluetooth ein.';

  @override
  String get pair => 'Koppeln';

  @override
  String get disconnect => 'Trennen';

  @override
  String forgetDevice(String name) {
    return '$name entfernen?';
  }

  @override
  String get forgetDeviceNote =>
      'Um es wieder zu nutzen, versetze es in den Kopplungsmodus und kopple es hier.';

  @override
  String get forgetPlayingNote =>
      'Der Ton kommt wieder von Helma. Um es wieder zu nutzen, kopple es neu.';

  @override
  String get bluetoothVolumeNote =>
      'Ein Bluetooth-Gerät spielt, daher gilt das Bluetooth-Maximum.';

  @override
  String updateInstalled(String version) {
    return 'Installierte Version: $version';
  }

  @override
  String get updateChecking => 'Suche nach einer neuen Version…';

  @override
  String get updateUpToDate => 'Helma ist auf dem neuesten Stand.';

  @override
  String updateAvailable(String version) {
    return 'Version $version ist verfügbar.';
  }

  @override
  String updateSize(String size) {
    return 'Download: $size';
  }

  @override
  String get updateInstall => 'Installieren';

  @override
  String get updateCheck => 'Erneut suchen';

  @override
  String updateConfirm(String version) {
    return 'Version $version installieren?';
  }

  @override
  String get updateConfirmNote =>
      'Helma startet neu, und was gerade läuft, hört auf. Schalte sie nicht aus, bis sie wieder da ist.';

  @override
  String updateDownloading(String percent) {
    return 'Lade herunter… $percent';
  }

  @override
  String updateStepCopy(String version) {
    return 'Prüfe Version $version…';
  }

  @override
  String updateStepInstall(String version) {
    return 'Installiere Version $version…';
  }

  @override
  String updateStepRestart(String version) {
    return 'Starte mit Version $version neu…';
  }

  @override
  String updateStepCheck(String version) {
    return 'Prüfe, ob Version $version läuft…';
  }

  @override
  String updateStepRollback(String version) {
    return 'Version $version ist nicht gestartet. Zurück zur Version von vorher…';
  }

  @override
  String get updateTakes => 'Das dauert etwa 3 Minuten.';

  @override
  String updateTimeLeft(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Noch etwa $minutes Minuten.',
      one: 'Noch etwa 1 Minute.',
    );
    return '$_temp0';
  }

  @override
  String get updateAlmostDone => 'Gleich fertig.';

  @override
  String get updateDontSwitchOff => 'Schalte Helma nicht aus.';

  @override
  String updateDone(String version) {
    return 'Helma hat jetzt Version $version.';
  }

  @override
  String updateRolledBack(String version) {
    return 'Version $version ist nicht richtig gestartet. Helma läuft wieder mit der Version von vorher.';
  }

  @override
  String get updateFailed => 'Das Update wurde nicht installiert.';

  @override
  String updateNeedsSetup(String version) {
    return 'Version $version lässt sich hier nicht installieren. Helma muss zuerst am Computer neu eingerichtet werden.';
  }

  @override
  String get updateOffline =>
      'Kein Internet. Verbinde Helma mit dem WLAN und versuche es noch einmal.';

  @override
  String get updateUnreachable =>
      'Helma konnte die Liste der Versionen nicht abrufen.';

  @override
  String get updateSignature =>
      'Die neue Version ist nicht mit einem Schlüssel signiert, dem Helma vertraut. Sie wurde nicht installiert.';

  @override
  String get updatePower =>
      'Der Akku ist zu schwach. Lade Helma auf und versuche es noch einmal.';

  @override
  String get updateDisk =>
      'Kein Platz mehr für das Update. Lösche zuerst ein paar Geschichten oder etwas Musik.';

  @override
  String get updateChecksum =>
      'Der Download war beschädigt. Versuche es noch einmal.';

  @override
  String get updateSetupFirst =>
      'Updates sind auf dieser Helma nicht eingerichtet. Sie muss am Computer neu eingerichtet werden.';

  @override
  String get updateInterrupted =>
      'Helma wurde während des Updates ausgeschaltet. Es wurde nichts geändert.';

  @override
  String get joinGpiWifiNote =>
      'Das verbindet nur das Handy mit Helma. Dein WLAN-Passwort kommt in Schritt 2.';

  @override
  String get phoneJoined => 'Verbunden';

  @override
  String get waitingForPhone => 'Warte auf das Handy…';

  @override
  String stepOf(int step, int total) {
    return 'Schritt $step von $total';
  }

  @override
  String get welcomeTitle => 'Willkommen bei Helma';

  @override
  String get welcomeLanguage => 'Wähle deine Sprache';

  @override
  String get welcomeLook => 'Wähle ein Design';

  @override
  String get welcomeLookNote => 'Kinder können es in den Einstellungen ändern.';

  @override
  String get welcomeWifi =>
      'Helma braucht WLAN, um Musik vom Handy zu holen, für Updates und für Spotify. Was im Regal steht, läuft auch ohne.';

  @override
  String get chooseNetwork => 'Netzwerk wählen';

  @override
  String get skipForNow => 'Überspringen';

  @override
  String get timeZone => 'Zeitzone';

  @override
  String get timeZoneNote => 'Wähle eine Stadt mit deiner Uhrzeit.';

  @override
  String get welcomeDone => 'Alles bereit!';

  @override
  String welcomeDoneNote(
    String settings,
    String parentMode,
    String manageLibrary,
  ) {
    return 'Die Regale sind noch leer. Geschichten und Musik kommen unter $settings > $parentMode > $manageLibrary dazu.';
  }

  @override
  String get start => 'Los geht\'s';

  @override
  String get jump => 'Springen';

  @override
  String get chooseOtherNetwork => 'Anderes Netzwerk wählen';
}
