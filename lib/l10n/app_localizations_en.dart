// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Words from Home';

  @override
  String get homePhrasebook => 'Phrasebook';

  @override
  String get homeRecord => 'Record';

  @override
  String get homeValidate => 'Check';

  @override
  String get homeSpeakers => 'Speakers';

  @override
  String get homeExport => 'Export';

  @override
  String get homeSettings => 'Settings';

  @override
  String get topicAll => 'All';

  @override
  String get search => 'Search';

  @override
  String get noMatches => 'Nothing matches';

  @override
  String recordedProgress(int done, int total) {
    return '$done of $total items recorded';
  }

  @override
  String badgeEarned(int count) {
    return '$count items: earned';
  }

  @override
  String badgeNotYet(int count) {
    return '$count items: not yet';
  }

  @override
  String badgeAllEarned(int count) {
    return 'All $count items: earned';
  }

  @override
  String badgeAllNotYet(int count) {
    return 'All $count items: not yet';
  }

  @override
  String get badgeAll => 'All';

  @override
  String get keepGoing => 'Keep going';

  @override
  String milestoneThanks(int count) {
    return 'You have recorded $count items. Thank you!';
  }

  @override
  String get noText => 'No text yet';

  @override
  String get noRecordingYet => 'No recording yet';

  @override
  String get play => 'Play';

  @override
  String get stop => 'Stop';

  @override
  String get save => 'Save';

  @override
  String get cancel => 'Cancel';

  @override
  String get discard => 'Discard';

  @override
  String get next => 'Next';

  @override
  String get done => 'Done';

  @override
  String get registerSpeaker => 'New speaker';

  @override
  String get speakerNumber => 'Speaker number';

  @override
  String get varietyHeading => 'Which language do they speak?';

  @override
  String get varietyOther => 'Other';

  @override
  String get varietyUnknown => 'Not sure';

  @override
  String get scopesHeading => 'Their recordings may be:';

  @override
  String get scopePhrasebook => 'Played to others in the phrasebook';

  @override
  String get scopeTraining => 'Used to train speech and translation tools';

  @override
  String get scopeShare => 'Shared outside the project';

  @override
  String get scopesRequired => 'Tick at least one.';

  @override
  String get consentAudioHeading => 'Spoken confirmation';

  @override
  String get consentAudioRequired => 'Record the speaker saying they agree.';

  @override
  String get consentExplanationHeading => 'Play or read this to the speaker';

  @override
  String get placeholderExplanation => 'Placeholder explanation: not for real use';

  @override
  String get placeholderRegistrationOff => 'Registration is off until the community agrees the explanation.';

  @override
  String get keepNumberTitle => 'Keep this number';

  @override
  String get keepNumberBody =>
      'This is the speaker\'s number. They keep it, for example as a photo of this screen, to withdraw later.';

  @override
  String get noSpeakers => 'No speakers yet.';

  @override
  String get withdraw => 'Withdraw';

  @override
  String get withdrawTitle => 'Withdraw a speaker';

  @override
  String withdrawConfirm(String id, int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count recordings', one: '1 recording');
    return 'Withdraw $id? This deletes $_temp0 and the spoken consent from this phone. It cannot be undone.';
  }

  @override
  String get withdrawn => 'Withdrawn';

  @override
  String withdrawDone(String id) {
    return '$id withdrawn. Their recordings are deleted.';
  }

  @override
  String withdrawFailed(String error) {
    return 'Withdrawal failed: $error. Try again.';
  }

  @override
  String get invalidSpeakerNumber => 'That is not a speaker number';

  @override
  String get unknownSpeaker => 'No speaker has that number';

  @override
  String get chooseSpeaker => 'Who is speaking?';

  @override
  String get changeSpeaker => 'Change speaker';

  @override
  String get chooseValidator => 'Who is checking?';

  @override
  String get chooseMode => 'What will they record?';

  @override
  String get modePhrase => 'Say a phrase';

  @override
  String get modeRead => 'Read aloud';

  @override
  String get modeTranslate => 'Translate';

  @override
  String get modeFree => 'Free speech';

  @override
  String get englishSentence => 'English sentence';

  @override
  String nothingToRead(String script) {
    return 'Nothing to read in $script yet.';
  }

  @override
  String get record => 'Record';

  @override
  String get recordAgain => 'Record again';

  @override
  String secondsLeft(int seconds) {
    return '$seconds s left';
  }

  @override
  String textLabel(String script) {
    return 'Text in $script (optional)';
  }

  @override
  String get transcribe => 'Transcribe';

  @override
  String transcribeNote(String languages) {
    return 'A draft from a model trained on $languages. Please correct it.';
  }

  @override
  String transcribeFailed(String error) {
    return 'Transcription failed: $error';
  }

  @override
  String get saved => 'Saved';

  @override
  String get backToList => 'Back to list';

  @override
  String saveFailed(String error) {
    return 'Could not save: $error';
  }

  @override
  String get microphoneDenied => 'Allow the microphone to record.';

  @override
  String recordingFailed(String error) {
    return 'Recording failed: $error';
  }

  @override
  String get nothingToValidate => 'Nothing to check.';

  @override
  String get verdictOk => 'Good';

  @override
  String get verdictBad => 'Bad';

  @override
  String get correctText => 'Correct the text (optional)';

  @override
  String exportSummary(int recordings, int speakers, int withdrawn) {
    return '$recordings recordings · $speakers speakers · $withdrawn withdrawn';
  }

  @override
  String get exportButton => 'Export zip';

  @override
  String get exportNote =>
      'This zip holds the recordings of every speaker who allowed training or sharing and has not withdrawn, and the number of every speaker who has withdrawn. The recordings of phrasebook-only speakers stay on this phone. Give it only to the community\'s data keeper.';

  @override
  String exportFailed(String error) {
    return 'Export failed: $error';
  }

  @override
  String get scriptHeading => 'Script';

  @override
  String get languageHeading => 'Language';

  @override
  String get regionHeading => 'Country';

  @override
  String get homePoint => 'Point';

  @override
  String packSwitchFailed(String error) {
    return 'Could not open that language: $error';
  }

  @override
  String unreadablePackTitle(String language) {
    return '$language cannot be opened';
  }

  @override
  String get unreadablePackBody =>
      'This language\'s recordings on this phone cannot be read. Nothing has been changed or deleted. Keep the app installed, and ask the data holder the consent explanation names for help.';

  @override
  String uploadsUnreadablePack(String language) {
    return '$language: its recordings on this phone cannot be read, so they are not uploading. Ask the data holder the consent explanation names for help.';
  }

  @override
  String unreadablePackOpen(String language) {
    return 'Open $language';
  }

  @override
  String get speechModelHeading => 'Speech recognition';

  @override
  String modelTrainedOn(String languages) {
    return 'Trained on $languages only.';
  }

  @override
  String modelDetails(String licence, int size) {
    return '$licence · $size MB';
  }

  @override
  String get modelInstalled => 'Installed';

  @override
  String get modelDownload => 'Download';

  @override
  String get modelImport => 'Import files';

  @override
  String modelImportHint(String files) {
    return 'Choose these files: $files';
  }

  @override
  String get modelRemove => 'Remove';

  @override
  String get modelRemovePartial => 'Remove partial download';

  @override
  String modelFailed(String error) {
    return 'Failed: $error. Try again to continue.';
  }

  @override
  String get noModels => 'No speech model for this language.';

  @override
  String get licences => 'Licences';

  @override
  String get serverHeading => 'Server';

  @override
  String get serverNotJoined => 'Not joined: nothing is uploaded.';

  @override
  String serverJoined(String server) {
    return 'Joined $server';
  }

  @override
  String serverRevoked(String server) {
    return '$server revoked this phone\'s access. To join again as this phone, ask the operator for a rejoin code.';
  }

  @override
  String get serverScan => 'Scan code';

  @override
  String get serverPaste => 'Paste code';

  @override
  String get serverPasteTitle => 'Paste the join code';

  @override
  String get serverPasteHint => 'The text under the QR code on the dashboard';

  @override
  String get serverJoin => 'Join';

  @override
  String serverJoinTitle(String server) {
    return 'Join $server?';
  }

  @override
  String get serverJoinBody =>
      'This phone will upload this language\'s recordings to this server. Join only the server of the data holder the consent explanation names.';

  @override
  String get serverBadCode => 'This is not a join code.';

  @override
  String get serverRefused =>
      'The server refused this code. It may have been used or have expired, so ask for a new one.';

  @override
  String get serverUnreachable => 'Could not reach the server. Check the connection and try again.';

  @override
  String get serverNotUnderstood => 'The server\'s answer was not understood. Check the code is for this app.';

  @override
  String serverOtherLanguage(String published, String open) {
    return 'This server collects $published, not $open, so this phone has not joined it. To record $published, add it from Add a language with this code.';
  }

  @override
  String get serverLeave => 'Leave';

  @override
  String serverLeaveTitle(String server) {
    return 'Leave $server?';
  }

  @override
  String get serverLeaveBody =>
      'This phone stops uploading this language\'s recordings. To join again as this phone, ask the operator for a rejoin code.';

  @override
  String get serverLeftUnconfirmed =>
      'Left, but the server could not be reached. Ask its operator to revoke this phone.';

  @override
  String get homeUploads => 'Uploads';

  @override
  String get homeVolunteers => 'Volunteers and settings';

  @override
  String get homeUploadsAllSent => 'All sent';

  @override
  String homeUploadsWaiting(int count) {
    return '$count waiting to upload';
  }

  @override
  String homeUploadsRefused(int count) {
    return '$count refused by the server';
  }

  @override
  String get homeUploadsRevoked => 'The server stopped this phone uploading';

  @override
  String uploadsWaiting(int count) {
    return '$count waiting';
  }

  @override
  String uploadsUploaded(int count) {
    return '$count uploaded';
  }

  @override
  String uploadsRefused(int count) {
    return '$count refused';
  }

  @override
  String uploadsStayOnPhone(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: 'stay', one: 'stays');
    return '$count $_temp0 on this phone';
  }

  @override
  String uploadsStaysOnPhone(String speaker) {
    return '$speaker · Phrasebook only, so it stays on this phone.';
  }

  @override
  String get uploadsNow => 'Upload now';

  @override
  String get uploadsEmpty => 'Nothing recorded yet.';

  @override
  String uploadsRefusedBecause(String speaker, String reason) {
    return '$speaker · $reason';
  }

  @override
  String get refusalOwnedElsewhere => 'Another phone sent this speaker first.';

  @override
  String get refusalConsent => 'The server found no consent for this.';

  @override
  String get refusalAudio => 'The audio is damaged or missing.';

  @override
  String get refusalTooLarge => 'Too large for the server.';

  @override
  String get refusalImmutable => 'Changed in a way the server does not accept.';

  @override
  String refusalOther(String code) {
    return 'Refused by the server ($code).';
  }

  @override
  String get pictureBird => 'Bird';

  @override
  String get pictureFish => 'Fish';

  @override
  String get pictureTree => 'Tree';

  @override
  String get pictureFlower => 'Flower';

  @override
  String get pictureMoon => 'Moon';

  @override
  String get pictureSun => 'Sun';

  @override
  String get pictureStar => 'Star';

  @override
  String get pictureLeaf => 'Leaf';

  @override
  String get pictureButterfly => 'Butterfly';

  @override
  String get pictureElephant => 'Elephant';

  @override
  String get pictureTurtle => 'Turtle';

  @override
  String get pictureRabbit => 'Rabbit';

  @override
  String get pictureCat => 'Cat';

  @override
  String get pictureDog => 'Dog';

  @override
  String get pictureHorse => 'Horse';

  @override
  String get pictureBuffalo => 'Buffalo';

  @override
  String get pictureRooster => 'Rooster';

  @override
  String get pictureFrog => 'Frog';

  @override
  String get pictureMountain => 'Mountain';

  @override
  String get pictureRainbow => 'Rainbow';

  @override
  String get pictureRice => 'Rice';

  @override
  String get pictureBanana => 'Banana';

  @override
  String get pictureMango => 'Mango';

  @override
  String get pictureCorn => 'Corn';

  @override
  String get colourDarkBlue => 'Dark blue';

  @override
  String get colourPurple => 'Purple';

  @override
  String get colourRed => 'Red';

  @override
  String get colourOrange => 'Orange';

  @override
  String get colourTurquoise => 'Turquoise';

  @override
  String get colourPaleYellow => 'Pale yellow';

  @override
  String speakerPicture(String picture, String colour) {
    return '$picture, $colour';
  }

  @override
  String get changePicture => 'Change picture';

  @override
  String get choosePicture => 'Choose a picture and a colour. They show beside the number, to find it by.';

  @override
  String get addLanguageTitle => 'Add a language';

  @override
  String get addLanguageBody => 'Scan the code an organiser shows you, or paste the link or join code they sent you.';

  @override
  String get addLanguagePasteHint => 'Link or join code';

  @override
  String get addLanguageAdd => 'Add';

  @override
  String get addLanguageTooNew => 'Update the app to use this language.';

  @override
  String get addLanguageRefused =>
      'A file of this language was not as it should be, so nothing was kept. Try again, or tell whoever gave you the link.';

  @override
  String get addLanguageMoved => 'That address has moved. Ask whoever gave you the link for the new one.';

  @override
  String get addLanguageUnreachable => 'Could not reach the language\'s address. Check the connection and try again.';

  @override
  String get addLanguageNoPack =>
      'This server publishes no language yet. Ask the data holder who runs it to publish one.';

  @override
  String addLanguageAlreadyJoined(String server) {
    return 'This language has already joined $server, so it was not joined again. To join another server, leave that one first in Settings, Server.';
  }

  @override
  String get addLanguageNotUnderstood => 'That is not a language link or join code.';

  @override
  String addLanguageInvalid(String reason) {
    return 'This language cannot be used: $reason';
  }

  @override
  String addLanguageAlreadyInstalled(String language, String server) {
    return '$language is already installed, from $server.';
  }

  @override
  String addLanguageReplaceTitle(String language) {
    return 'Replace $language?';
  }

  @override
  String addLanguageReplaceBody(String language, String server) {
    return '$language on this phone no longer opens. Replace it with the one from $server? Its recordings stay on the phone.';
  }

  @override
  String get addLanguageReplace => 'Replace';

  @override
  String get updateOnMobileData => 'Download language updates on mobile data';

  @override
  String get updateOnMobileDataHint =>
      'When off, new versions of a language download only on Wi-Fi without a data limit.';

  @override
  String addLanguageNotReplaced(String server, String language) {
    return '$server now publishes $language, a different language, so nothing was replaced.';
  }

  @override
  String addLanguageReplaceOnlyFrom(String language, String server) {
    return '$language on this phone no longer opens, and this address cannot replace it. $server, the server it has joined, may.';
  }

  @override
  String addLanguageReplaceNotJoined(String language) {
    return '$language on this phone no longer opens, and this address cannot replace it.';
  }

  @override
  String consentExplanationFrom(String address) {
    return 'From $address';
  }

  @override
  String packUpdated(String name, String version) {
    return '$name was updated to version $version';
  }
}
