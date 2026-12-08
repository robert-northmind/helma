import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_sv.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
    Locale('sv'),
  ];

  /// Home tile and shelf heading: audiobooks and radio plays
  ///
  /// In en, this message translates to:
  /// **'Stories'**
  String get stories;

  /// Home tile and shelf heading
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get music;

  /// Home tile: the learning games
  ///
  /// In en, this message translates to:
  /// **'Learn'**
  String get learn;

  /// Button hint in a learning game: Y says again what to do
  ///
  /// In en, this message translates to:
  /// **'Hear again'**
  String get hearAgain;

  /// Home tile and screen title
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// Settings row and screen title
  ///
  /// In en, this message translates to:
  /// **'Manage library'**
  String get manageLibrary;

  /// Settings row: the look
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// Settings row
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// Settings row
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi'**
  String get wifi;

  /// Settings row
  ///
  /// In en, this message translates to:
  /// **'Bluetooth'**
  String get bluetooth;

  /// Settings row
  ///
  /// In en, this message translates to:
  /// **'Software update'**
  String get softwareUpdate;

  /// Settings row
  ///
  /// In en, this message translates to:
  /// **'Parent mode'**
  String get parentMode;

  /// A settings row that does nothing yet
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get later;

  /// Look name: an 8-bit handheld
  ///
  /// In en, this message translates to:
  /// **'Pocket'**
  String get lookPocket;

  /// Look name: cut paper
  ///
  /// In en, this message translates to:
  /// **'Picture book'**
  String get lookPictureBook;

  /// Look name: an 80s tape deck
  ///
  /// In en, this message translates to:
  /// **'Cassette'**
  String get lookCassette;

  /// Empty Stories shelf
  ///
  /// In en, this message translates to:
  /// **'No stories yet'**
  String get noStoriesYet;

  /// Empty Music shelf
  ///
  /// In en, this message translates to:
  /// **'No music yet'**
  String get noMusicYet;

  /// Before 'Settings → Parent mode → Manage library' on an empty shelf
  ///
  /// In en, this message translates to:
  /// **'Add some:'**
  String get addSome;

  /// Now playing before anything played
  ///
  /// In en, this message translates to:
  /// **'Nothing played yet'**
  String get nothingPlayedYet;

  /// A cover's page that starts from the beginning
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get ready;

  /// A cover's page that resumes
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continuePlaying;

  /// Where a cover would start
  ///
  /// In en, this message translates to:
  /// **'Start from the beginning'**
  String get startFromBeginning;

  /// Header while playing
  ///
  /// In en, this message translates to:
  /// **'Now playing'**
  String get nowPlaying;

  /// Header while paused
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get paused;

  /// Header between pressing play and hearing a Spotify item; moving dots follow it
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get startingToPlay;

  /// Parent mode row and screen title: the loudest the device plays
  ///
  /// In en, this message translates to:
  /// **'Max volume'**
  String get maxVolume;

  /// Max volume row: which of speaker and headphones the sound comes out of now
  ///
  /// In en, this message translates to:
  /// **'In use'**
  String get volumeInUse;

  /// Max volume: the device's own speaker
  ///
  /// In en, this message translates to:
  /// **'Speaker'**
  String get speaker;

  /// Max volume: headphones plugged into the device
  ///
  /// In en, this message translates to:
  /// **'Headphones'**
  String get headphones;

  /// An album's song list failed
  ///
  /// In en, this message translates to:
  /// **'The songs could not be read'**
  String get songsUnreadable;

  /// Manage library failed
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again in a moment.'**
  String get somethingWentWrong;

  /// Manage library without Wi-Fi
  ///
  /// In en, this message translates to:
  /// **'Connect Helma to Wi-Fi to manage the library'**
  String get connectWifi;

  /// Button hint: Y makes a new link and code
  ///
  /// In en, this message translates to:
  /// **'New code'**
  String get newCode;

  /// Button hint: B goes back
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// Next to the QR code
  ///
  /// In en, this message translates to:
  /// **'Scan with a phone'**
  String get scanWithPhone;

  /// Manage library: what the upload site is for
  ///
  /// In en, this message translates to:
  /// **'The phone or computer must be on the same Wi-Fi as Helma. There you add, rename, move and delete stories and music.'**
  String get sameWifiNote;

  /// Semantics label of the QR code
  ///
  /// In en, this message translates to:
  /// **'QR code'**
  String get qrCode;

  /// An album's tracks
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 song} other{{count} songs}}'**
  String songCount(int count);

  /// A story's tracks
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 chapter} other{{count} chapters}}'**
  String chapterCount(int count);

  /// Albums in a music series
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 album} other{{count} albums}}'**
  String albumCount(int count);

  /// Stories in a series
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 story} other{{count} stories}}'**
  String storyCount(int count);

  /// Where a one-track item resumes, e.g. 'at 3:41'
  ///
  /// In en, this message translates to:
  /// **'at {time}'**
  String resumeAt(String time);

  /// Which track plays, e.g. '2 of 12'
  ///
  /// In en, this message translates to:
  /// **'{index} of {total}'**
  String trackOf(int index, int total);

  /// Under the elapsed time: the track's length
  ///
  /// In en, this message translates to:
  /// **'of {time}'**
  String lengthOf(String time);

  /// Manage library: the site's address, shown bold
  ///
  /// In en, this message translates to:
  /// **'or open {address} on a computer'**
  String orOpenOnComputer(String address);

  /// Manage library: the 4-digit code
  ///
  /// In en, this message translates to:
  /// **'Code: {code}'**
  String code(String code);

  /// Settings row: how long the screen stays on without a press
  ///
  /// In en, this message translates to:
  /// **'Screen timeout'**
  String get screenTimeout;

  /// Screen timeout: the screen never turns off
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get never;

  /// Screen timeout, e.g. '30 sec'
  ///
  /// In en, this message translates to:
  /// **'{seconds} sec'**
  String secondsShort(int seconds);

  /// Screen timeout, e.g. '2 min'
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String minutesShort(int minutes);

  /// Settings row and screen title: storage, memory, temperature
  ///
  /// In en, this message translates to:
  /// **'Device info'**
  String get deviceInfo;

  /// Device info: free storage for music and stories
  ///
  /// In en, this message translates to:
  /// **'Free space'**
  String get freeSpace;

  /// Device info: free RAM
  ///
  /// In en, this message translates to:
  /// **'Free memory'**
  String get freeMemory;

  /// Device info: e.g. '50.1 GB of 53.5 GB'
  ///
  /// In en, this message translates to:
  /// **'{free} of {total}'**
  String amountOf(String free, String total);

  /// Device info: the chip's temperature
  ///
  /// In en, this message translates to:
  /// **'Temperature'**
  String get temperature;

  /// Device info: whether the supply voltage is enough
  ///
  /// In en, this message translates to:
  /// **'Power'**
  String get power;

  /// Device info: the voltage is fine
  ///
  /// In en, this message translates to:
  /// **'Good'**
  String get powerOk;

  /// Device info: under-voltage now (flat battery or weak charger)
  ///
  /// In en, this message translates to:
  /// **'Weak'**
  String get powerLow;

  /// Device info: under-voltage earlier since Helma started, fine now
  ///
  /// In en, this message translates to:
  /// **'Weak since start'**
  String get powerWasLow;

  /// Device info: no Wi-Fi network
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get notConnected;

  /// Device info
  ///
  /// In en, this message translates to:
  /// **'IP address'**
  String get ipAddress;

  /// Device info: how many stories and albums
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get library;

  /// Device info: time since Helma started
  ///
  /// In en, this message translates to:
  /// **'Running for'**
  String get runningFor;

  /// Device info: time since start, e.g. '2 d 4 h'
  ///
  /// In en, this message translates to:
  /// **'{days} d {hours} h'**
  String uptimeDays(int days, int hours);

  /// Device info: time since start, e.g. '3 h 9 min'
  ///
  /// In en, this message translates to:
  /// **'{hours} h {minutes} min'**
  String uptimeHours(int hours, int minutes);

  /// Device info: time since start, e.g. '12 min'
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String uptimeMinutes(int minutes);

  /// Device info: the installed software's date and commit
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get version;

  /// Parent mode: asks for the PIN
  ///
  /// In en, this message translates to:
  /// **'Enter the parent PIN'**
  String get enterParentPin;

  /// Parent mode, the first time: choose a 4-digit PIN
  ///
  /// In en, this message translates to:
  /// **'Choose a parent PIN'**
  String get chooseParentPin;

  /// Under 'Choose a parent PIN'
  ///
  /// In en, this message translates to:
  /// **'Four digits that open Parent mode. Keep them from the kids.'**
  String get chooseParentPinNote;

  /// Change PIN: the new one
  ///
  /// In en, this message translates to:
  /// **'Choose a new PIN'**
  String get newParentPin;

  /// Choosing a PIN: the second time, to check
  ///
  /// In en, this message translates to:
  /// **'Enter it again'**
  String get repeatPin;

  /// A wrong parent PIN
  ///
  /// In en, this message translates to:
  /// **'Wrong PIN'**
  String get wrongPin;

  /// Choosing a PIN: the second entry differed
  ///
  /// In en, this message translates to:
  /// **'The two didn\'t match. Choose again.'**
  String get pinsDontMatch;

  /// After several wrong PINs
  ///
  /// In en, this message translates to:
  /// **'Too many tries. Wait {seconds} s.'**
  String pinWait(int seconds);

  /// Parent mode row and screen title
  ///
  /// In en, this message translates to:
  /// **'Change PIN'**
  String get changePin;

  /// Button hint: A goes to the next digit
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// Button hint: A confirms
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// Wi-Fi switched on
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get on;

  /// Wi-Fi switched off
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get off;

  /// Wi-Fi: heading over the saved networks
  ///
  /// In en, this message translates to:
  /// **'Saved networks'**
  String get savedNetworks;

  /// Wi-Fi: heading over networks in range that aren't saved
  ///
  /// In en, this message translates to:
  /// **'Other networks nearby'**
  String get otherNetworks;

  /// Wi-Fi: the network Helma is on
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connected;

  /// Wi-Fi: joining this network
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get connecting;

  /// Wi-Fi: a saved network that isn't around
  ///
  /// In en, this message translates to:
  /// **'Not in range'**
  String get notInRange;

  /// Wi-Fi: the last try failed, likely a wrong password
  ///
  /// In en, this message translates to:
  /// **'Check the password'**
  String get checkPassword;

  /// Wi-Fi: the last try didn't find the network
  ///
  /// In en, this message translates to:
  /// **'Not found'**
  String get networkNotFound;

  /// Wi-Fi: the last try failed
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect'**
  String get couldNotConnect;

  /// Wi-Fi: a network without a password
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get openNetwork;

  /// Wi-Fi: a network with a password
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get needsPassword;

  /// Wi-Fi: a company network Helma can't join
  ///
  /// In en, this message translates to:
  /// **'Not supported'**
  String get notSupported;

  /// Wi-Fi: status line
  ///
  /// In en, this message translates to:
  /// **'Connected to {name}'**
  String wifiConnectedTo(String name);

  /// Wi-Fi: status line while joining
  ///
  /// In en, this message translates to:
  /// **'Connecting to {name}…'**
  String wifiConnectingTo(String name);

  /// Wi-Fi: status line
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi is off'**
  String get wifiIsOff;

  /// Wi-Fi: NetworkManager isn't answering
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi isn\'t available right now'**
  String get wifiUnavailable;

  /// Button hint: A joins the selected network
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// Button hint: A switches Wi-Fi
  ///
  /// In en, this message translates to:
  /// **'On/Off'**
  String get switchOnOff;

  /// Button hint: X forgets the selected network
  ///
  /// In en, this message translates to:
  /// **'Forget'**
  String get forget;

  /// Button hint: Y looks for networks again
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// Button hint: B cancels
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Wi-Fi: asks before forgetting a saved network
  ///
  /// In en, this message translates to:
  /// **'Forget {name}?'**
  String forgetNetwork(String name);

  /// Under 'Forget …?' for the network Helma is on
  ///
  /// In en, this message translates to:
  /// **'Helma goes offline until it joins another network.'**
  String get forgetCurrentNote;

  /// Under 'Forget …?'
  ///
  /// In en, this message translates to:
  /// **'To join it again, it has to be added again.'**
  String get forgetForgetNote;

  /// Wi-Fi: picked a company (802.1X) or old WEP network
  ///
  /// In en, this message translates to:
  /// **'Helma can\'t join this kind of network.'**
  String get enterpriseNote;

  /// Wi-Fi: tried to connect while Wi-Fi is off
  ///
  /// In en, this message translates to:
  /// **'Turn Wi-Fi on first.'**
  String get turnWifiOnFirst;

  /// Wi-Fi: after 'Not found'
  ///
  /// In en, this message translates to:
  /// **'Helma sees only 2.4 GHz networks.'**
  String get only24GhzNote;

  /// Title of the screen where a phone sends a network's password
  ///
  /// In en, this message translates to:
  /// **'Add network'**
  String get addNetwork;

  /// Add network: under 'Scan with a phone'; name is the network
  ///
  /// In en, this message translates to:
  /// **'Then type the password for {name} there.'**
  String typePasswordThere(String name);

  /// Add network: the page's address to type instead of scanning
  ///
  /// In en, this message translates to:
  /// **'or open {address}'**
  String orOpenAddress(String address);

  /// Add network: note at the bottom
  ///
  /// In en, this message translates to:
  /// **'The phone must be on the same Wi-Fi as Helma.'**
  String get addSameWifiNote;

  /// Add network: before the phone sent a password
  ///
  /// In en, this message translates to:
  /// **'Waiting for the password…'**
  String get waitingForPassword;

  /// Add network: wrong password
  ///
  /// In en, this message translates to:
  /// **'That password didn\'t work. Try again on the phone.'**
  String get passwordDidntWork;

  /// Add network: the network went out of range
  ///
  /// In en, this message translates to:
  /// **'Helma can\'t find the network any more. It sees only 2.4 GHz networks.'**
  String get addNotFound;

  /// Add network: joining failed for another reason
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t join it. Try again on the phone.'**
  String get addFailed;

  /// Add network: Helma is offline
  ///
  /// In en, this message translates to:
  /// **'Helma isn\'t on Wi-Fi. Y starts its own Wi-Fi for the phone.'**
  String get addNeedsWifi;

  /// Add network: Wi-Fi went off or the network is gone
  ///
  /// In en, this message translates to:
  /// **'This network can\'t be added right now.'**
  String get cantAddNetwork;

  /// Parent mode: Wi-Fi row while the hotspot is on
  ///
  /// In en, this message translates to:
  /// **'Helma\'s own Wi-Fi'**
  String get hotspot;

  /// Wi-Fi screen status while the hotspot is on
  ///
  /// In en, this message translates to:
  /// **'Helma\'s own Wi-Fi is on'**
  String get hotspotIsOn;

  /// Add network via hotspot, step 1: title over the QR code that joins the phone to Helma's own Wi-Fi
  ///
  /// In en, this message translates to:
  /// **'Connect your phone to Helma'**
  String get joinGpiWifi;

  /// Add network via hotspot: the hotspot's name
  ///
  /// In en, this message translates to:
  /// **'Network: {name}'**
  String hotspotNetwork(String name);

  /// Add network via hotspot: the hotspot's password
  ///
  /// In en, this message translates to:
  /// **'Password: {password}'**
  String hotspotPassword(String password);

  /// Add network via hotspot, step 2: title over the second QR code (the password page)
  ///
  /// In en, this message translates to:
  /// **'Now scan this new code'**
  String get scanAgain;

  /// Hint for left/right: show the other QR code
  ///
  /// In en, this message translates to:
  /// **'Other step'**
  String get otherStep;

  /// Y hint: let the phone join Helma's own Wi-Fi
  ///
  /// In en, this message translates to:
  /// **'Helma\'s Wi-Fi'**
  String get useGpiWifi;

  /// Y hint: the phone uses the same Wi-Fi as Helma
  ///
  /// In en, this message translates to:
  /// **'Same Wi-Fi'**
  String get useSameWifi;

  /// Add network: the hotspot is starting
  ///
  /// In en, this message translates to:
  /// **'Starting Helma\'s Wi-Fi…'**
  String get startingHotspot;

  /// Add network: the hotspot didn't start
  ///
  /// In en, this message translates to:
  /// **'Helma couldn\'t start its own Wi-Fi. Y tries again.'**
  String get hotspotFailed;

  /// Button hint and screen title: put what Spotify plays on a shelf
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// Save: pick Stories or Music
  ///
  /// In en, this message translates to:
  /// **'Where does it go?'**
  String get saveWhere;

  /// Save: pick no series, an existing one or a new one
  ///
  /// In en, this message translates to:
  /// **'In a series?'**
  String get saveWhichSeries;

  /// Save: the item stands alone on its shelf
  ///
  /// In en, this message translates to:
  /// **'No series'**
  String get noSeries;

  /// Save: make a new series, named after the artist
  ///
  /// In en, this message translates to:
  /// **'New series: {name}'**
  String newSeries(String name);

  /// Save: waiting for the service
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get saving;

  /// Save: under Saving…
  ///
  /// In en, this message translates to:
  /// **'This takes a few seconds. The music stops for a moment.'**
  String get savingNote;

  /// Save: it failed
  ///
  /// In en, this message translates to:
  /// **'That didn\'t work. Try again.'**
  String get saveFailed;

  /// Save: Spotify can't play now
  ///
  /// In en, this message translates to:
  /// **'Spotify isn\'t available right now.'**
  String get spotifyUnavailable;

  /// Save: nothing to save any more
  ///
  /// In en, this message translates to:
  /// **'Spotify isn\'t playing any more.'**
  String get spotifyStopped;

  /// Button hint: A tries once more
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// Parent mode, Learn: how many of a game's items the child knows and is practising
  ///
  /// In en, this message translates to:
  /// **'{known} known, {practising} practising'**
  String learnCounts(int known, int practising);

  /// Parent mode, Learn: a game never played
  ///
  /// In en, this message translates to:
  /// **'Not played yet'**
  String get learnNotPlayed;

  /// Parent mode, Learn: heading over tips for parents
  ///
  /// In en, this message translates to:
  /// **'Try together'**
  String get learnTryTogether;

  /// Parent mode, Learn: a tip for parents
  ///
  /// In en, this message translates to:
  /// **'Ask what time it is on a real clock when something happens: dinner, bedtime.'**
  String get learnTipClock;

  /// Parent mode, Learn: a tip for parents
  ///
  /// In en, this message translates to:
  /// **'Count things together: stairs, plates, toy cars. Ask which pile has more.'**
  String get learnTipCount;

  /// Parent mode, Learn: a tip for parents
  ///
  /// In en, this message translates to:
  /// **'Ask what sound a word starts with: Mama, Sonne, Ball.'**
  String get learnTipLetters;

  /// Parent mode, Learn: a tip for parents
  ///
  /// In en, this message translates to:
  /// **'Sitting with your child while they play helps more than anything in the games.'**
  String get learnTipTogether;

  /// Notice over any screen: a Spotify item was started without Wi-Fi
  ///
  /// In en, this message translates to:
  /// **'Spotify needs Wi-Fi.'**
  String get spotifyNeedsWifi;

  /// Notice over any screen: Spotify did not start an item
  ///
  /// In en, this message translates to:
  /// **'Spotify can\'t play right now.'**
  String get spotifyCantPlay;

  /// Parent mode row and screen title: the listening timer
  ///
  /// In en, this message translates to:
  /// **'Timer'**
  String get timer;

  /// Timer row: how long the child may listen
  ///
  /// In en, this message translates to:
  /// **'Length'**
  String get timerLength;

  /// Timer row: what happens at the end
  ///
  /// In en, this message translates to:
  /// **'When time is up'**
  String get timerWhenUp;

  /// Timer mode: stop and play a jingle
  ///
  /// In en, this message translates to:
  /// **'Play a sound'**
  String get timerAlarm;

  /// Timer mode: stop and lock until the parent PIN
  ///
  /// In en, this message translates to:
  /// **'Lock Helma'**
  String get timerLock;

  /// Timer row: start the timer
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get timerStart;

  /// Timer row while one runs: start a new one
  ///
  /// In en, this message translates to:
  /// **'Start again'**
  String get timerStartAgain;

  /// Timer row while one runs
  ///
  /// In en, this message translates to:
  /// **'Cancel timer'**
  String get timerCancel;

  /// Big text when the listening timer ran out
  ///
  /// In en, this message translates to:
  /// **'Time\'s up!'**
  String get timeUp;

  /// Under Time's up (alarm): any button closes it
  ///
  /// In en, this message translates to:
  /// **'Press any button'**
  String get timeUpPress;

  /// Under Time's up when Helma is locked
  ///
  /// In en, this message translates to:
  /// **'A grown-up can unlock it'**
  String get timeUpLocked;

  /// Button hint and row on the lock screen
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlock;

  /// Parent mode's Timer row: time left, e.g. 18 min
  ///
  /// In en, this message translates to:
  /// **'{left} left'**
  String timerLeft(String left);

  /// Lock screen row after the PIN: start another timer
  ///
  /// In en, this message translates to:
  /// **'{minutes} more minutes'**
  String moreMinutes(int minutes);

  /// Bluetooth screen: status line while off
  ///
  /// In en, this message translates to:
  /// **'Bluetooth is off'**
  String get bluetoothIsOff;

  /// Bluetooth screen: no adapter, or it doesn't answer
  ///
  /// In en, this message translates to:
  /// **'Bluetooth isn\'t available right now'**
  String get bluetoothUnavailable;

  /// Bluetooth screen: under the switch while off
  ///
  /// In en, this message translates to:
  /// **'Turn it on to play through wireless headphones or a speaker.'**
  String get bluetoothOffNote;

  /// Bluetooth screen: status line, sound goes to a Bluetooth device
  ///
  /// In en, this message translates to:
  /// **'Sound plays on {name}'**
  String soundOnDevice(String name);

  /// Bluetooth screen: status line, on but nothing connected
  ///
  /// In en, this message translates to:
  /// **'Sound plays on Helma'**
  String get soundOnGpi;

  /// Bluetooth screen: header over paired devices
  ///
  /// In en, this message translates to:
  /// **'My devices'**
  String get myDevices;

  /// Bluetooth screen: header over devices found that aren't paired
  ///
  /// In en, this message translates to:
  /// **'Nearby'**
  String get nearbyDevices;

  /// Bluetooth screen: a device the sound plays on now
  ///
  /// In en, this message translates to:
  /// **'Playing here'**
  String get playingHere;

  /// Bluetooth screen: a device being paired
  ///
  /// In en, this message translates to:
  /// **'Pairing…'**
  String get pairing;

  /// Bluetooth screen: a device being disconnected
  ///
  /// In en, this message translates to:
  /// **'Disconnecting…'**
  String get disconnecting;

  /// Bluetooth screen: looking for devices nearby
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get searching;

  /// Bluetooth screen: a search found nothing
  ///
  /// In en, this message translates to:
  /// **'Put your headphones or speaker in pairing mode. Y searches again.'**
  String get bluetoothNothingFound;

  /// Bluetooth device row: off or out of range
  ///
  /// In en, this message translates to:
  /// **'Not found'**
  String get btNotFound;

  /// Bluetooth device row: pairing was refused or timed out
  ///
  /// In en, this message translates to:
  /// **'Didn\'t pair'**
  String get btPairingMode;

  /// Bluetooth device row: its pairing no longer matches
  ///
  /// In en, this message translates to:
  /// **'Needs pairing again'**
  String get btPairedElsewhere;

  /// Bluetooth device row: it doesn't play sound
  ///
  /// In en, this message translates to:
  /// **'Doesn\'t play sound'**
  String get btNotAudio;

  /// Bluetooth screen: under the list for a device that wasn't found
  ///
  /// In en, this message translates to:
  /// **'Not found. Is it switched on and close by?'**
  String get btNotFoundNote;

  /// Bluetooth screen: under the list after pairing failed
  ///
  /// In en, this message translates to:
  /// **'Put it in pairing mode and try again.'**
  String get btPairingModeNote;

  /// Bluetooth screen: under the list, the device was paired with something else since
  ///
  /// In en, this message translates to:
  /// **'It was paired with something else since. Forget it, then pair it again.'**
  String get btPairedElsewhereNote;

  /// Bluetooth screen: under the list, the device can't play sound
  ///
  /// In en, this message translates to:
  /// **'This device doesn\'t play sound.'**
  String get btNotAudioNote;

  /// Bluetooth screen: under the list after another failure
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect. Try again, or switch it off and on.'**
  String get btFailedNote;

  /// Bluetooth screen: a press that needs Bluetooth on
  ///
  /// In en, this message translates to:
  /// **'Turn Bluetooth on first.'**
  String get turnBluetoothOnFirst;

  /// Button hint: pair and connect a device nearby
  ///
  /// In en, this message translates to:
  /// **'Pair'**
  String get pair;

  /// Button hint: disconnect the connected device
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// Bluetooth: asks before forgetting a paired device
  ///
  /// In en, this message translates to:
  /// **'Forget {name}?'**
  String forgetDevice(String name);

  /// Bluetooth: under Forget …?
  ///
  /// In en, this message translates to:
  /// **'To use it again, put it in pairing mode and pair it here.'**
  String get forgetDeviceNote;

  /// Bluetooth: under Forget …? when it plays now
  ///
  /// In en, this message translates to:
  /// **'The sound goes back to Helma. To use it again, pair it again.'**
  String get forgetPlayingNote;

  /// Max volume: a Bluetooth device plays now
  ///
  /// In en, this message translates to:
  /// **'A Bluetooth device is playing, so the Bluetooth max applies.'**
  String get bluetoothVolumeNote;

  /// Software update: the version that runs, e.g. 0.2.0 (123)
  ///
  /// In en, this message translates to:
  /// **'Installed version: {version}'**
  String updateInstalled(String version);

  /// Software update: a check runs
  ///
  /// In en, this message translates to:
  /// **'Looking for a new version…'**
  String get updateChecking;

  /// Software update: nothing newer was found
  ///
  /// In en, this message translates to:
  /// **'Helma is up to date.'**
  String get updateUpToDate;

  /// Software update: a newer version was found
  ///
  /// In en, this message translates to:
  /// **'Version {version} is available.'**
  String updateAvailable(String version);

  /// Software update: how big the download is, e.g. 187 MB
  ///
  /// In en, this message translates to:
  /// **'Download: {size}'**
  String updateSize(String size);

  /// Button hint: install the new version
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get updateInstall;

  /// Button hint: look for a new version again
  ///
  /// In en, this message translates to:
  /// **'Look again'**
  String get updateCheck;

  /// Software update: asks before installing
  ///
  /// In en, this message translates to:
  /// **'Install version {version}?'**
  String updateConfirm(String version);

  /// Software update: under Install version …?
  ///
  /// In en, this message translates to:
  /// **'Helma restarts, and what plays stops. Don\'t switch it off until it is back.'**
  String get updateConfirmNote;

  /// Software update: downloading, with how far, e.g. 42 %
  ///
  /// In en, this message translates to:
  /// **'Downloading… {percent}'**
  String updateDownloading(String percent);

  /// Software update, installing: the download is checked
  ///
  /// In en, this message translates to:
  /// **'Checking version {version}…'**
  String updateStepCopy(String version);

  /// Software update, installing: the new version is unpacked
  ///
  /// In en, this message translates to:
  /// **'Installing version {version}…'**
  String updateStepInstall(String version);

  /// Software update, installing: the player restarts into the new version
  ///
  /// In en, this message translates to:
  /// **'Restarting with version {version}…'**
  String updateStepRestart(String version);

  /// Software update, installing: the new version has to prove it runs
  ///
  /// In en, this message translates to:
  /// **'Checking that version {version} works…'**
  String updateStepCheck(String version);

  /// Software update, installing: the new version failed and the old one is put back
  ///
  /// In en, this message translates to:
  /// **'Version {version} didn\'t start. Going back to the version from before…'**
  String updateStepRollback(String version);

  /// Software update, installing: how long, when progress isn't known
  ///
  /// In en, this message translates to:
  /// **'This takes about 3 minutes.'**
  String get updateTakes;

  /// Software update, installing: rough time left
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =1{About 1 minute left.} other{About {minutes} minutes left.}}'**
  String updateTimeLeft(int minutes);

  /// Software update, installing: under a minute left
  ///
  /// In en, this message translates to:
  /// **'Almost done.'**
  String get updateAlmostDone;

  /// Software update: while installing
  ///
  /// In en, this message translates to:
  /// **'Don\'t switch Helma off.'**
  String get updateDontSwitchOff;

  /// Software update: the new version runs
  ///
  /// In en, this message translates to:
  /// **'Helma now has version {version}.'**
  String updateDone(String version);

  /// Software update: the new version didn't come up and the old one runs again
  ///
  /// In en, this message translates to:
  /// **'Version {version} didn\'t start properly. Helma runs the version from before.'**
  String updateRolledBack(String version);

  /// Software update: the install was refused or interrupted
  ///
  /// In en, this message translates to:
  /// **'The update wasn\'t installed.'**
  String get updateFailed;

  /// Software update: the new version needs the device set up again from a computer
  ///
  /// In en, this message translates to:
  /// **'Version {version} can\'t be installed from here. Helma has to be set up from a computer again first.'**
  String updateNeedsSetup(String version);

  /// Software update: no internet
  ///
  /// In en, this message translates to:
  /// **'No internet. Connect Helma to Wi-Fi and try again.'**
  String get updateOffline;

  /// Software update: the list of releases couldn't be read
  ///
  /// In en, this message translates to:
  /// **'Helma couldn\'t get the list of versions.'**
  String get updateUnreachable;

  /// Software update: the release isn't signed by an accepted key
  ///
  /// In en, this message translates to:
  /// **'The new version isn\'t signed with a key Helma trusts, so it wasn\'t installed.'**
  String get updateSignature;

  /// Software update: under-voltage
  ///
  /// In en, this message translates to:
  /// **'The battery is too low. Charge Helma and try again.'**
  String get updatePower;

  /// Software update: not enough free space
  ///
  /// In en, this message translates to:
  /// **'No space left for the update. Remove a few stories or some music first.'**
  String get updateDisk;

  /// Software update: the download was damaged
  ///
  /// In en, this message translates to:
  /// **'The download was damaged. Try again.'**
  String get updateChecksum;

  /// Software update: this device was never set up for updates
  ///
  /// In en, this message translates to:
  /// **'Updates aren\'t set up on this Helma. It has to be set up from a computer again.'**
  String get updateSetupFirst;

  /// Software update: the device was switched off while installing
  ///
  /// In en, this message translates to:
  /// **'Helma was switched off during the update. Nothing was changed.'**
  String get updateInterrupted;

  /// Add network via hotspot, step 1: says this isn't the home Wi-Fi's password yet
  ///
  /// In en, this message translates to:
  /// **'This only links the phone to Helma. Your Wi-Fi password comes in step 2.'**
  String get joinGpiWifiNote;

  /// Add network via hotspot, step 2: the phone joined Helma's Wi-Fi
  ///
  /// In en, this message translates to:
  /// **'Phone connected'**
  String get phoneJoined;

  /// Add network via hotspot, step 1: status
  ///
  /// In en, this message translates to:
  /// **'Waiting for the phone…'**
  String get waitingForPhone;

  /// Which step of a few this is, e.g. Step 1 of 2
  ///
  /// In en, this message translates to:
  /// **'Step {step} of {total}'**
  String stepOf(int step, int total);

  /// First-start setup: its title
  ///
  /// In en, this message translates to:
  /// **'Welcome to Helma'**
  String get welcomeTitle;

  /// First-start setup, language step
  ///
  /// In en, this message translates to:
  /// **'Choose your language'**
  String get welcomeLanguage;

  /// First-start setup, look step
  ///
  /// In en, this message translates to:
  /// **'Pick a look'**
  String get welcomeLook;

  /// First-start setup, look step: note
  ///
  /// In en, this message translates to:
  /// **'Kids can change it under Settings.'**
  String get welcomeLookNote;

  /// First-start setup, Wi-Fi step: why
  ///
  /// In en, this message translates to:
  /// **'Helma uses Wi-Fi to get music from your phone, for updates and for Spotify. What is on the shelves plays without it.'**
  String get welcomeWifi;

  /// First-start setup, Wi-Fi step: opens the Wi-Fi list
  ///
  /// In en, this message translates to:
  /// **'Choose a network'**
  String get chooseNetwork;

  /// First-start setup: button hint, leave a step out
  ///
  /// In en, this message translates to:
  /// **'Skip for now'**
  String get skipForNow;

  /// Parent mode row and screen title: the clock's time zone
  ///
  /// In en, this message translates to:
  /// **'Time zone'**
  String get timeZone;

  /// Time zone screen: what to do
  ///
  /// In en, this message translates to:
  /// **'Pick a city that has your time.'**
  String get timeZoneNote;

  /// First-start setup, last step: title
  ///
  /// In en, this message translates to:
  /// **'All set!'**
  String get welcomeDone;

  /// First-start setup, last step: where to add stories and music; the placeholders are the names of the screens
  ///
  /// In en, this message translates to:
  /// **'The shelves are still empty. Add stories and music under {settings} > {parentMode} > {manageLibrary}.'**
  String welcomeDoneNote(
    String settings,
    String parentMode,
    String manageLibrary,
  );

  /// First-start setup, last step: button hint, go to the home screen
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get start;

  /// Hint for left/right in a long list: move several rows at once
  ///
  /// In en, this message translates to:
  /// **'Jump'**
  String get jump;

  /// First-start setup, Wi-Fi step, once connected: opens the Wi-Fi list
  ///
  /// In en, this message translates to:
  /// **'Choose another network'**
  String get chooseOtherNetwork;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en', 'sv'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'sv':
      return AppLocalizationsSv();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
