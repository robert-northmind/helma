// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Swedish (`sv`).
class AppLocalizationsSv extends AppLocalizations {
  AppLocalizationsSv([String locale = 'sv']) : super(locale);

  @override
  String get stories => 'Sagor';

  @override
  String get music => 'Musik';

  @override
  String get learn => 'Lära';

  @override
  String get hearAgain => 'Lyssna igen';

  @override
  String get settings => 'Inställningar';

  @override
  String get manageLibrary => 'Hantera bibliotek';

  @override
  String get theme => 'Tema';

  @override
  String get language => 'Språk';

  @override
  String get wifi => 'Wi-Fi';

  @override
  String get bluetooth => 'Bluetooth';

  @override
  String get softwareUpdate => 'Uppdatering';

  @override
  String get parentMode => 'Föräldraläge';

  @override
  String get later => 'Senare';

  @override
  String get lookPocket => 'Pocket';

  @override
  String get lookPictureBook => 'Bilderbok';

  @override
  String get lookCassette => 'Kassett';

  @override
  String get noStoriesYet => 'Inga sagor än';

  @override
  String get noMusicYet => 'Ingen musik än';

  @override
  String get addSome => 'Lägg till:';

  @override
  String get nothingPlayedYet => 'Inget har spelats än';

  @override
  String get ready => 'Redo';

  @override
  String get continuePlaying => 'Fortsätt';

  @override
  String get startFromBeginning => 'Börja från början';

  @override
  String get nowPlaying => 'Spelas nu';

  @override
  String get paused => 'Pausad';

  @override
  String get startingToPlay => 'Laddar';

  @override
  String get maxVolume => 'Maxvolym';

  @override
  String get volumeInUse => 'Används';

  @override
  String get speaker => 'Högtalare';

  @override
  String get headphones => 'Hörlurar';

  @override
  String get songsUnreadable => 'Låtarna kunde inte läsas';

  @override
  String get somethingWentWrong => 'Något gick fel. Försök igen om en stund.';

  @override
  String get connectWifi =>
      'Anslut Helma till Wi-Fi för att hantera biblioteket';

  @override
  String get newCode => 'Ny kod';

  @override
  String get back => 'Tillbaka';

  @override
  String get scanWithPhone => 'Skanna med mobilen';

  @override
  String get sameWifiNote =>
      'Mobilen eller datorn måste vara anslutna till samma Wi-Fi som Helma. Där lägger du till, byter namn på, flyttar och tar bort sagor och musik.';

  @override
  String get qrCode => 'QR-kod';

  @override
  String songCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count låtar',
      one: '1 låt',
    );
    return '$_temp0';
  }

  @override
  String chapterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kapitel',
      one: '1 kapitel',
    );
    return '$_temp0';
  }

  @override
  String albumCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count album',
      one: '1 album',
    );
    return '$_temp0';
  }

  @override
  String storyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sagor',
      one: '1 saga',
    );
    return '$_temp0';
  }

  @override
  String resumeAt(String time) {
    return 'från $time';
  }

  @override
  String trackOf(int index, int total) {
    return '$index av $total';
  }

  @override
  String lengthOf(String time) {
    return 'av $time';
  }

  @override
  String orOpenOnComputer(String address) {
    return 'eller öppna $address på en dator';
  }

  @override
  String code(String code) {
    return 'Kod: $code';
  }

  @override
  String get screenTimeout => 'Skärmsläckning';

  @override
  String get never => 'Aldrig';

  @override
  String secondsShort(int seconds) {
    return '$seconds sek';
  }

  @override
  String minutesShort(int minutes) {
    return '$minutes min';
  }

  @override
  String get deviceInfo => 'Enhetsinfo';

  @override
  String get freeSpace => 'Ledigt utrymme';

  @override
  String get freeMemory => 'Ledigt minne';

  @override
  String amountOf(String free, String total) {
    return '$free av $total';
  }

  @override
  String get temperature => 'Temperatur';

  @override
  String get power => 'Strömförsörjning';

  @override
  String get powerOk => 'Bra';

  @override
  String get powerLow => 'För svag';

  @override
  String get powerWasLow => 'Svag sedan start';

  @override
  String get notConnected => 'Inte ansluten';

  @override
  String get ipAddress => 'IP-adress';

  @override
  String get library => 'Bibliotek';

  @override
  String get runningFor => 'Har varit på';

  @override
  String uptimeDays(int days, int hours) {
    return '$days d $hours tim';
  }

  @override
  String uptimeHours(int hours, int minutes) {
    return '$hours tim $minutes min';
  }

  @override
  String uptimeMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get version => 'Version';

  @override
  String get enterParentPin => 'Ange föräldrakoden';

  @override
  String get chooseParentPin => 'Välj en föräldrakod';

  @override
  String get chooseParentPinNote =>
      'Fyra siffror som öppnar Föräldraläge. Håll dem hemliga för barnen.';

  @override
  String get newParentPin => 'Välj en ny kod';

  @override
  String get repeatPin => 'Ange den igen';

  @override
  String get wrongPin => 'Fel kod';

  @override
  String get pinsDontMatch => 'Koderna var olika. Välj igen.';

  @override
  String pinWait(int seconds) {
    return 'För många försök. Vänta $seconds s.';
  }

  @override
  String get changePin => 'Byt kod';

  @override
  String get next => 'Nästa';

  @override
  String get ok => 'OK';

  @override
  String get on => 'På';

  @override
  String get off => 'Av';

  @override
  String get savedNetworks => 'Sparade nätverk';

  @override
  String get otherNetworks => 'Andra nätverk i närheten';

  @override
  String get connected => 'Ansluten';

  @override
  String get connecting => 'Ansluter…';

  @override
  String get notInRange => 'Inte i närheten';

  @override
  String get checkPassword => 'Kontrollera lösenordet';

  @override
  String get networkNotFound => 'Hittades inte';

  @override
  String get couldNotConnect => 'Kunde inte ansluta';

  @override
  String get openNetwork => 'Öppet';

  @override
  String get needsPassword => 'Lösenord';

  @override
  String get notSupported => 'Stöds inte';

  @override
  String wifiConnectedTo(String name) {
    return 'Ansluten till $name';
  }

  @override
  String wifiConnectingTo(String name) {
    return 'Ansluter till $name…';
  }

  @override
  String get wifiIsOff => 'Wi-Fi är av';

  @override
  String get wifiUnavailable => 'Wi-Fi är inte tillgängligt just nu';

  @override
  String get connect => 'Anslut';

  @override
  String get switchOnOff => 'På/Av';

  @override
  String get forget => 'Glöm';

  @override
  String get search => 'Sök';

  @override
  String get cancel => 'Avbryt';

  @override
  String forgetNetwork(String name) {
    return 'Glömma $name?';
  }

  @override
  String get forgetCurrentNote =>
      'Helma kopplas från tills hon ansluter till ett annat nätverk.';

  @override
  String get forgetForgetNote =>
      'För att ansluta igen måste det läggas till på nytt.';

  @override
  String get enterpriseNote =>
      'Helma kan inte ansluta till den här sortens nätverk.';

  @override
  String get turnWifiOnFirst => 'Slå på Wi-Fi först.';

  @override
  String get only24GhzNote => 'Helma ser bara 2,4 GHz-nätverk.';

  @override
  String get addNetwork => 'Lägg till nätverk';

  @override
  String typePasswordThere(String name) {
    return 'Skriv sedan lösenordet för $name där.';
  }

  @override
  String orOpenAddress(String address) {
    return 'eller öppna $address';
  }

  @override
  String get addSameWifiNote =>
      'Telefonen måste vara på samma Wi-Fi som Helma.';

  @override
  String get waitingForPassword => 'Väntar på lösenordet…';

  @override
  String get passwordDidntWork =>
      'Lösenordet fungerade inte. Försök igen på telefonen.';

  @override
  String get addNotFound =>
      'Helma hittar inte nätverket längre. Hon ser bara 2,4 GHz-nätverk.';

  @override
  String get addFailed =>
      'Det gick inte att ansluta. Försök igen på telefonen.';

  @override
  String get addNeedsWifi =>
      'Helma är inte på Wi-Fi. Y startar hennes eget Wi-Fi för telefonen.';

  @override
  String get cantAddNetwork => 'Nätverket kan inte läggas till just nu.';

  @override
  String get hotspot => 'Helmas eget Wi-Fi';

  @override
  String get hotspotIsOn => 'Helmas eget Wi-Fi är på';

  @override
  String get joinGpiWifi => 'Anslut mobilen till Helma';

  @override
  String hotspotNetwork(String name) {
    return 'Nätverk: $name';
  }

  @override
  String hotspotPassword(String password) {
    return 'Lösenord: $password';
  }

  @override
  String get scanAgain => 'Skanna nu den nya koden';

  @override
  String get otherStep => 'Andra steget';

  @override
  String get useGpiWifi => 'Helmas Wi-Fi';

  @override
  String get useSameWifi => 'Samma Wi-Fi';

  @override
  String get startingHotspot => 'Startar Helmas Wi-Fi…';

  @override
  String get hotspotFailed =>
      'Helma kunde inte starta sitt eget Wi-Fi. Y försöker igen.';

  @override
  String get save => 'Spara';

  @override
  String get saveWhere => 'Var ska den ligga?';

  @override
  String get saveWhichSeries => 'I en serie?';

  @override
  String get noSeries => 'Ingen serie';

  @override
  String newSeries(String name) {
    return 'Ny serie: $name';
  }

  @override
  String get saving => 'Sparar…';

  @override
  String get savingNote => 'Det tar några sekunder. Musiken tystnar en stund.';

  @override
  String get saveFailed => 'Det gick inte. Försök igen.';

  @override
  String get spotifyUnavailable => 'Spotify är inte tillgängligt just nu.';

  @override
  String get spotifyStopped => 'Spotify spelar inte längre.';

  @override
  String get tryAgain => 'Försök igen';

  @override
  String learnCounts(int known, int practising) {
    return '$known kan, $practising övas';
  }

  @override
  String get learnNotPlayed => 'Inte spelat än';

  @override
  String get learnTryTogether => 'Prova tillsammans';

  @override
  String get learnTipClock =>
      'Fråga vad klockan är på en riktig klocka när något händer: middag, läggdags.';

  @override
  String get learnTipCount =>
      'Räkna saker tillsammans: trappsteg, tallrikar, leksaksbilar. Fråga var det finns fler.';

  @override
  String get learnTipLetters =>
      'Fråga vilket ljud ett ord börjar med: Mama, Sonne, Ball.';

  @override
  String get learnTipTogether =>
      'Att sitta bredvid när barnet spelar hjälper mer än något i spelen.';

  @override
  String get spotifyNeedsWifi => 'Spotify behöver Wi-Fi.';

  @override
  String get spotifyCantPlay => 'Spotify kan inte spela just nu.';

  @override
  String get timer => 'Timer';

  @override
  String get timerLength => 'Längd';

  @override
  String get timerWhenUp => 'När tiden är slut';

  @override
  String get timerAlarm => 'Spela ett ljud';

  @override
  String get timerLock => 'Lås Helma';

  @override
  String get timerStart => 'Starta';

  @override
  String get timerStartAgain => 'Starta om';

  @override
  String get timerCancel => 'Avbryt timern';

  @override
  String get timeUp => 'Tiden är slut!';

  @override
  String get timeUpPress => 'Tryck på en knapp';

  @override
  String get timeUpLocked => 'En vuxen kan låsa upp';

  @override
  String get unlock => 'Lås upp';

  @override
  String timerLeft(String left) {
    return '$left kvar';
  }

  @override
  String moreMinutes(int minutes) {
    return '$minutes minuter till';
  }

  @override
  String get bluetoothIsOff => 'Bluetooth är av';

  @override
  String get bluetoothUnavailable => 'Bluetooth är inte tillgängligt just nu';

  @override
  String get bluetoothOffNote =>
      'Slå på för att lyssna med trådlösa hörlurar eller högtalare.';

  @override
  String soundOnDevice(String name) {
    return 'Ljudet går till $name';
  }

  @override
  String get soundOnGpi => 'Ljudet kommer från Helma';

  @override
  String get myDevices => 'Mina enheter';

  @override
  String get nearbyDevices => 'I närheten';

  @override
  String get playingHere => 'Spelar här';

  @override
  String get pairing => 'Parkopplar…';

  @override
  String get disconnecting => 'Kopplar från…';

  @override
  String get searching => 'Söker…';

  @override
  String get bluetoothNothingFound =>
      'Sätt hörlurarna eller högtalaren i parkopplingsläge. Y söker igen.';

  @override
  String get btNotFound => 'Hittades inte';

  @override
  String get btPairingMode => 'Kunde inte parkoppla';

  @override
  String get btPairedElsewhere => 'Behöver parkopplas igen';

  @override
  String get btNotAudio => 'Spelar inte ljud';

  @override
  String get btNotFoundNote => 'Hittades inte. Är den påslagen och nära?';

  @override
  String get btPairingModeNote =>
      'Sätt den i parkopplingsläge och försök igen.';

  @override
  String get btPairedElsewhereNote =>
      'Den har parkopplats med något annat sedan dess. Glöm den och parkoppla den igen.';

  @override
  String get btNotAudioNote => 'Den här enheten spelar inte ljud.';

  @override
  String get btFailedNote =>
      'Kunde inte ansluta. Försök igen, eller stäng av och slå på den.';

  @override
  String get turnBluetoothOnFirst => 'Slå på Bluetooth först.';

  @override
  String get pair => 'Parkoppla';

  @override
  String get disconnect => 'Koppla från';

  @override
  String forgetDevice(String name) {
    return 'Glömma $name?';
  }

  @override
  String get forgetDeviceNote =>
      'För att använda den igen: sätt den i parkopplingsläge och parkoppla här.';

  @override
  String get forgetPlayingNote =>
      'Ljudet går tillbaka till Helma. Parkoppla enheten igen för att använda den.';

  @override
  String get bluetoothVolumeNote =>
      'En Bluetooth-enhet spelar, så Bluetooth-gränsen gäller.';

  @override
  String updateInstalled(String version) {
    return 'Installerad version: $version';
  }

  @override
  String get updateChecking => 'Söker efter en ny version…';

  @override
  String get updateUpToDate => 'Helma har den senaste versionen.';

  @override
  String updateAvailable(String version) {
    return 'Version $version finns.';
  }

  @override
  String updateSize(String size) {
    return 'Nedladdning: $size';
  }

  @override
  String get updateInstall => 'Installera';

  @override
  String get updateCheck => 'Sök igen';

  @override
  String updateConfirm(String version) {
    return 'Installera version $version?';
  }

  @override
  String get updateConfirmNote =>
      'Helma startar om och det som spelas stannar. Stäng inte av henne förrän hon är tillbaka.';

  @override
  String updateDownloading(String percent) {
    return 'Laddar ner… $percent';
  }

  @override
  String updateStepCopy(String version) {
    return 'Kontrollerar version $version…';
  }

  @override
  String updateStepInstall(String version) {
    return 'Installerar version $version…';
  }

  @override
  String updateStepRestart(String version) {
    return 'Startar om med version $version…';
  }

  @override
  String updateStepCheck(String version) {
    return 'Kontrollerar att version $version fungerar…';
  }

  @override
  String updateStepRollback(String version) {
    return 'Version $version startade inte. Går tillbaka till versionen från förut…';
  }

  @override
  String get updateTakes => 'Det tar ungefär 3 minuter.';

  @override
  String updateTimeLeft(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Ungefär $minutes minuter kvar.',
      one: 'Ungefär 1 minut kvar.',
    );
    return '$_temp0';
  }

  @override
  String get updateAlmostDone => 'Snart klart.';

  @override
  String get updateDontSwitchOff => 'Stäng inte av Helma.';

  @override
  String updateDone(String version) {
    return 'Helma har nu version $version.';
  }

  @override
  String updateRolledBack(String version) {
    return 'Version $version startade inte som den skulle. Helma kör versionen från förut.';
  }

  @override
  String get updateFailed => 'Uppdateringen installerades inte.';

  @override
  String updateNeedsSetup(String version) {
    return 'Version $version kan inte installeras härifrån. Helma måste först ställas in på nytt från en dator.';
  }

  @override
  String get updateOffline =>
      'Inget internet. Anslut Helma till Wi-Fi och försök igen.';

  @override
  String get updateUnreachable =>
      'Helma kunde inte hämta listan över versioner.';

  @override
  String get updateSignature =>
      'Den nya versionen är inte signerad med en nyckel som Helma litar på. Den installerades inte.';

  @override
  String get updatePower =>
      'Batteriet är för svagt. Ladda Helma och försök igen.';

  @override
  String get updateDisk =>
      'Ingen plats kvar för uppdateringen. Ta bort några sagor eller lite musik först.';

  @override
  String get updateChecksum => 'Nedladdningen var skadad. Försök igen.';

  @override
  String get updateSetupFirst =>
      'Uppdateringar är inte inställda på den här Helma. Hon måste ställas in på nytt från en dator.';

  @override
  String get updateInterrupted =>
      'Helma stängdes av under uppdateringen. Inget ändrades.';

  @override
  String get joinGpiWifiNote =>
      'Det kopplar bara mobilen till Helma. Ditt Wi-Fi-lösenord kommer i steg 2.';

  @override
  String get phoneJoined => 'Ansluten';

  @override
  String get waitingForPhone => 'Väntar på mobilen…';

  @override
  String stepOf(int step, int total) {
    return 'Steg $step av $total';
  }

  @override
  String get welcomeTitle => 'Välkommen till Helma';

  @override
  String get welcomeLanguage => 'Välj ditt språk';

  @override
  String get welcomeLook => 'Välj ett tema';

  @override
  String get welcomeLookNote => 'Barn kan ändra det under Inställningar.';

  @override
  String get welcomeWifi =>
      'Helma använder Wi-Fi för att hämta musik från mobilen, för uppdateringar och för Spotify. Det som står på hyllorna spelas utan.';

  @override
  String get chooseNetwork => 'Välj nätverk';

  @override
  String get skipForNow => 'Hoppa över';

  @override
  String get timeZone => 'Tidszon';

  @override
  String get timeZoneNote => 'Välj en stad som har din tid.';

  @override
  String get welcomeDone => 'Allt är klart!';

  @override
  String welcomeDoneNote(
    String settings,
    String parentMode,
    String manageLibrary,
  ) {
    return 'Hyllorna är fortfarande tomma. Lägg till sagor och musik under $settings > $parentMode > $manageLibrary.';
  }

  @override
  String get start => 'Sätt igång';

  @override
  String get jump => 'Hoppa';

  @override
  String get chooseOtherNetwork => 'Välj ett annat nätverk';
}
