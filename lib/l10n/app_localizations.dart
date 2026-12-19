import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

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
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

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
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Words from Home'**
  String get appTitle;

  /// No description provided for @homePhrasebook.
  ///
  /// In en, this message translates to:
  /// **'Phrasebook'**
  String get homePhrasebook;

  /// No description provided for @homeRecord.
  ///
  /// In en, this message translates to:
  /// **'Record'**
  String get homeRecord;

  /// No description provided for @homeValidate.
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get homeValidate;

  /// No description provided for @homeSpeakers.
  ///
  /// In en, this message translates to:
  /// **'Speakers'**
  String get homeSpeakers;

  /// No description provided for @homeExport.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get homeExport;

  /// No description provided for @homeSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get homeSettings;

  /// No description provided for @topicAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get topicAll;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @noMatches.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches'**
  String get noMatches;

  /// No description provided for @recordedProgress.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} items recorded'**
  String recordedProgress(int done, int total);

  /// No description provided for @badgeEarned.
  ///
  /// In en, this message translates to:
  /// **'{count} items: earned'**
  String badgeEarned(int count);

  /// No description provided for @badgeNotYet.
  ///
  /// In en, this message translates to:
  /// **'{count} items: not yet'**
  String badgeNotYet(int count);

  /// No description provided for @badgeAllEarned.
  ///
  /// In en, this message translates to:
  /// **'All {count} items: earned'**
  String badgeAllEarned(int count);

  /// No description provided for @badgeAllNotYet.
  ///
  /// In en, this message translates to:
  /// **'All {count} items: not yet'**
  String badgeAllNotYet(int count);

  /// No description provided for @badgeAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get badgeAll;

  /// No description provided for @keepGoing.
  ///
  /// In en, this message translates to:
  /// **'Keep going'**
  String get keepGoing;

  /// No description provided for @milestoneThanks.
  ///
  /// In en, this message translates to:
  /// **'You have recorded {count} items. Thank you!'**
  String milestoneThanks(int count);

  /// No description provided for @noText.
  ///
  /// In en, this message translates to:
  /// **'No text yet'**
  String get noText;

  /// No description provided for @noRecordingYet.
  ///
  /// In en, this message translates to:
  /// **'No recording yet'**
  String get noRecordingYet;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @stop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stop;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @discard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @registerSpeaker.
  ///
  /// In en, this message translates to:
  /// **'New speaker'**
  String get registerSpeaker;

  /// No description provided for @speakerNumber.
  ///
  /// In en, this message translates to:
  /// **'Speaker number'**
  String get speakerNumber;

  /// No description provided for @varietyHeading.
  ///
  /// In en, this message translates to:
  /// **'Which language do they speak?'**
  String get varietyHeading;

  /// No description provided for @varietyOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get varietyOther;

  /// No description provided for @varietyUnknown.
  ///
  /// In en, this message translates to:
  /// **'Not sure'**
  String get varietyUnknown;

  /// No description provided for @scopesHeading.
  ///
  /// In en, this message translates to:
  /// **'Their recordings may be:'**
  String get scopesHeading;

  /// No description provided for @scopePhrasebook.
  ///
  /// In en, this message translates to:
  /// **'Played to others in the phrasebook'**
  String get scopePhrasebook;

  /// No description provided for @scopeTraining.
  ///
  /// In en, this message translates to:
  /// **'Used to train speech and translation tools'**
  String get scopeTraining;

  /// No description provided for @scopeShare.
  ///
  /// In en, this message translates to:
  /// **'Shared outside the project'**
  String get scopeShare;

  /// No description provided for @scopesRequired.
  ///
  /// In en, this message translates to:
  /// **'Tick at least one.'**
  String get scopesRequired;

  /// No description provided for @consentAudioHeading.
  ///
  /// In en, this message translates to:
  /// **'Spoken confirmation'**
  String get consentAudioHeading;

  /// No description provided for @consentAudioRequired.
  ///
  /// In en, this message translates to:
  /// **'Record the speaker saying they agree.'**
  String get consentAudioRequired;

  /// No description provided for @consentExplanationHeading.
  ///
  /// In en, this message translates to:
  /// **'Play or read this to the speaker'**
  String get consentExplanationHeading;

  /// No description provided for @placeholderExplanation.
  ///
  /// In en, this message translates to:
  /// **'Placeholder explanation: not for real use'**
  String get placeholderExplanation;

  /// No description provided for @placeholderRegistrationOff.
  ///
  /// In en, this message translates to:
  /// **'Registration is off until the community agrees the explanation.'**
  String get placeholderRegistrationOff;

  /// No description provided for @keepNumberTitle.
  ///
  /// In en, this message translates to:
  /// **'Keep this number'**
  String get keepNumberTitle;

  /// No description provided for @keepNumberBody.
  ///
  /// In en, this message translates to:
  /// **'This is the speaker\'s number. They keep it, for example as a photo of this screen, to withdraw later.'**
  String get keepNumberBody;

  /// No description provided for @noSpeakers.
  ///
  /// In en, this message translates to:
  /// **'No speakers yet.'**
  String get noSpeakers;

  /// No description provided for @withdraw.
  ///
  /// In en, this message translates to:
  /// **'Withdraw'**
  String get withdraw;

  /// No description provided for @withdrawTitle.
  ///
  /// In en, this message translates to:
  /// **'Withdraw a speaker'**
  String get withdrawTitle;

  /// No description provided for @withdrawConfirm.
  ///
  /// In en, this message translates to:
  /// **'Withdraw {id}? This deletes {count, plural, =1{1 recording} other{{count} recordings}} and the spoken consent from this phone. It cannot be undone.'**
  String withdrawConfirm(String id, int count);

  /// No description provided for @withdrawn.
  ///
  /// In en, this message translates to:
  /// **'Withdrawn'**
  String get withdrawn;

  /// No description provided for @withdrawDone.
  ///
  /// In en, this message translates to:
  /// **'{id} withdrawn. Their recordings are deleted.'**
  String withdrawDone(String id);

  /// No description provided for @withdrawFailed.
  ///
  /// In en, this message translates to:
  /// **'Withdrawal failed: {error}. Try again.'**
  String withdrawFailed(String error);

  /// No description provided for @invalidSpeakerNumber.
  ///
  /// In en, this message translates to:
  /// **'That is not a speaker number'**
  String get invalidSpeakerNumber;

  /// No description provided for @unknownSpeaker.
  ///
  /// In en, this message translates to:
  /// **'No speaker has that number'**
  String get unknownSpeaker;

  /// No description provided for @chooseSpeaker.
  ///
  /// In en, this message translates to:
  /// **'Who is speaking?'**
  String get chooseSpeaker;

  /// No description provided for @changeSpeaker.
  ///
  /// In en, this message translates to:
  /// **'Change speaker'**
  String get changeSpeaker;

  /// No description provided for @chooseValidator.
  ///
  /// In en, this message translates to:
  /// **'Who is checking?'**
  String get chooseValidator;

  /// No description provided for @chooseMode.
  ///
  /// In en, this message translates to:
  /// **'What will they record?'**
  String get chooseMode;

  /// No description provided for @modePhrase.
  ///
  /// In en, this message translates to:
  /// **'Say a phrase'**
  String get modePhrase;

  /// No description provided for @modeRead.
  ///
  /// In en, this message translates to:
  /// **'Read aloud'**
  String get modeRead;

  /// No description provided for @modeTranslate.
  ///
  /// In en, this message translates to:
  /// **'Translate'**
  String get modeTranslate;

  /// No description provided for @modeFree.
  ///
  /// In en, this message translates to:
  /// **'Free speech'**
  String get modeFree;

  /// No description provided for @englishSentence.
  ///
  /// In en, this message translates to:
  /// **'English sentence'**
  String get englishSentence;

  /// No description provided for @nothingToRead.
  ///
  /// In en, this message translates to:
  /// **'Nothing to read in {script} yet.'**
  String nothingToRead(String script);

  /// No description provided for @record.
  ///
  /// In en, this message translates to:
  /// **'Record'**
  String get record;

  /// No description provided for @recordAgain.
  ///
  /// In en, this message translates to:
  /// **'Record again'**
  String get recordAgain;

  /// No description provided for @secondsLeft.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s left'**
  String secondsLeft(int seconds);

  /// No description provided for @textLabel.
  ///
  /// In en, this message translates to:
  /// **'Text in {script} (optional)'**
  String textLabel(String script);

  /// No description provided for @transcribe.
  ///
  /// In en, this message translates to:
  /// **'Transcribe'**
  String get transcribe;

  /// No description provided for @transcribeNote.
  ///
  /// In en, this message translates to:
  /// **'A draft from a model trained on {languages}. Please correct it.'**
  String transcribeNote(String languages);

  /// No description provided for @transcribeFailed.
  ///
  /// In en, this message translates to:
  /// **'Transcription failed: {error}'**
  String transcribeFailed(String error);

  /// No description provided for @saved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get saved;

  /// No description provided for @backToList.
  ///
  /// In en, this message translates to:
  /// **'Back to list'**
  String get backToList;

  /// No description provided for @saveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save: {error}'**
  String saveFailed(String error);

  /// No description provided for @microphoneDenied.
  ///
  /// In en, this message translates to:
  /// **'Allow the microphone to record.'**
  String get microphoneDenied;

  /// No description provided for @recordingFailed.
  ///
  /// In en, this message translates to:
  /// **'Recording failed: {error}'**
  String recordingFailed(String error);

  /// No description provided for @nothingToValidate.
  ///
  /// In en, this message translates to:
  /// **'Nothing to check.'**
  String get nothingToValidate;

  /// No description provided for @verdictOk.
  ///
  /// In en, this message translates to:
  /// **'Good'**
  String get verdictOk;

  /// No description provided for @verdictBad.
  ///
  /// In en, this message translates to:
  /// **'Bad'**
  String get verdictBad;

  /// No description provided for @correctText.
  ///
  /// In en, this message translates to:
  /// **'Correct the text (optional)'**
  String get correctText;

  /// No description provided for @exportSummary.
  ///
  /// In en, this message translates to:
  /// **'{recordings} recordings · {speakers} speakers · {withdrawn} withdrawn'**
  String exportSummary(int recordings, int speakers, int withdrawn);

  /// No description provided for @exportButton.
  ///
  /// In en, this message translates to:
  /// **'Export zip'**
  String get exportButton;

  /// No description provided for @exportNote.
  ///
  /// In en, this message translates to:
  /// **'This zip holds the recordings of every speaker who allowed training or sharing and has not withdrawn, and the number of every speaker who has withdrawn. The recordings of phrasebook-only speakers stay on this phone. Give it only to the community\'s data keeper.'**
  String get exportNote;

  /// No description provided for @exportFailed.
  ///
  /// In en, this message translates to:
  /// **'Export failed: {error}'**
  String exportFailed(String error);

  /// No description provided for @scriptHeading.
  ///
  /// In en, this message translates to:
  /// **'Script'**
  String get scriptHeading;

  /// No description provided for @languageHeading.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageHeading;

  /// No description provided for @regionHeading.
  ///
  /// In en, this message translates to:
  /// **'Country'**
  String get regionHeading;

  /// No description provided for @homePoint.
  ///
  /// In en, this message translates to:
  /// **'Point'**
  String get homePoint;

  /// No description provided for @packSwitchFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open that language: {error}'**
  String packSwitchFailed(String error);

  /// No description provided for @unreadablePackTitle.
  ///
  /// In en, this message translates to:
  /// **'{language} cannot be opened'**
  String unreadablePackTitle(String language);

  /// No description provided for @unreadablePackBody.
  ///
  /// In en, this message translates to:
  /// **'This language\'s recordings on this phone cannot be read. Nothing has been changed or deleted. Keep the app installed, and ask the data holder the consent explanation names for help.'**
  String get unreadablePackBody;

  /// No description provided for @uploadsUnreadablePack.
  ///
  /// In en, this message translates to:
  /// **'{language}: its recordings on this phone cannot be read, so they are not uploading. Ask the data holder the consent explanation names for help.'**
  String uploadsUnreadablePack(String language);

  /// No description provided for @unreadablePackOpen.
  ///
  /// In en, this message translates to:
  /// **'Open {language}'**
  String unreadablePackOpen(String language);

  /// No description provided for @speechModelHeading.
  ///
  /// In en, this message translates to:
  /// **'Speech recognition'**
  String get speechModelHeading;

  /// No description provided for @modelTrainedOn.
  ///
  /// In en, this message translates to:
  /// **'Trained on {languages} only.'**
  String modelTrainedOn(String languages);

  /// No description provided for @modelDetails.
  ///
  /// In en, this message translates to:
  /// **'{licence} · {size} MB'**
  String modelDetails(String licence, int size);

  /// No description provided for @modelInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get modelInstalled;

  /// No description provided for @modelDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get modelDownload;

  /// No description provided for @modelImport.
  ///
  /// In en, this message translates to:
  /// **'Import files'**
  String get modelImport;

  /// No description provided for @modelImportHint.
  ///
  /// In en, this message translates to:
  /// **'Choose these files: {files}'**
  String modelImportHint(String files);

  /// No description provided for @modelRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get modelRemove;

  /// No description provided for @modelRemovePartial.
  ///
  /// In en, this message translates to:
  /// **'Remove partial download'**
  String get modelRemovePartial;

  /// No description provided for @modelFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed: {error}. Try again to continue.'**
  String modelFailed(String error);

  /// No description provided for @noModels.
  ///
  /// In en, this message translates to:
  /// **'No speech model for this language.'**
  String get noModels;

  /// No description provided for @licences.
  ///
  /// In en, this message translates to:
  /// **'Licences'**
  String get licences;

  /// No description provided for @serverHeading.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get serverHeading;

  /// No description provided for @serverNotJoined.
  ///
  /// In en, this message translates to:
  /// **'Not joined: nothing is uploaded.'**
  String get serverNotJoined;

  /// No description provided for @serverJoined.
  ///
  /// In en, this message translates to:
  /// **'Joined {server}'**
  String serverJoined(String server);

  /// No description provided for @serverRevoked.
  ///
  /// In en, this message translates to:
  /// **'{server} revoked this phone\'s access. To join again as this phone, ask the operator for a rejoin code.'**
  String serverRevoked(String server);

  /// No description provided for @serverScan.
  ///
  /// In en, this message translates to:
  /// **'Scan code'**
  String get serverScan;

  /// No description provided for @serverPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste code'**
  String get serverPaste;

  /// No description provided for @serverPasteTitle.
  ///
  /// In en, this message translates to:
  /// **'Paste the join code'**
  String get serverPasteTitle;

  /// No description provided for @serverPasteHint.
  ///
  /// In en, this message translates to:
  /// **'The text under the QR code on the dashboard'**
  String get serverPasteHint;

  /// No description provided for @serverJoin.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get serverJoin;

  /// No description provided for @serverJoinTitle.
  ///
  /// In en, this message translates to:
  /// **'Join {server}?'**
  String serverJoinTitle(String server);

  /// No description provided for @serverJoinBody.
  ///
  /// In en, this message translates to:
  /// **'This phone will upload this language\'s recordings to this server. Join only the server of the data holder the consent explanation names.'**
  String get serverJoinBody;

  /// No description provided for @serverBadCode.
  ///
  /// In en, this message translates to:
  /// **'This is not a join code.'**
  String get serverBadCode;

  /// No description provided for @serverRefused.
  ///
  /// In en, this message translates to:
  /// **'The server refused this code. It may have been used or have expired, so ask for a new one.'**
  String get serverRefused;

  /// No description provided for @serverUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the server. Check the connection and try again.'**
  String get serverUnreachable;

  /// No description provided for @serverNotUnderstood.
  ///
  /// In en, this message translates to:
  /// **'The server\'s answer was not understood. Check the code is for this app.'**
  String get serverNotUnderstood;

  /// No description provided for @serverOtherLanguage.
  ///
  /// In en, this message translates to:
  /// **'This server collects {published}, not {open}, so this phone has not joined it. To record {published}, add it from Add a language with this code.'**
  String serverOtherLanguage(String published, String open);

  /// No description provided for @serverLeave.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get serverLeave;

  /// No description provided for @serverLeaveTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave {server}?'**
  String serverLeaveTitle(String server);

  /// No description provided for @serverLeaveBody.
  ///
  /// In en, this message translates to:
  /// **'This phone stops uploading this language\'s recordings. To join again as this phone, ask the operator for a rejoin code.'**
  String get serverLeaveBody;

  /// No description provided for @serverLeftUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Left, but the server could not be reached. Ask its operator to revoke this phone.'**
  String get serverLeftUnconfirmed;

  /// No description provided for @homeUploads.
  ///
  /// In en, this message translates to:
  /// **'Uploads'**
  String get homeUploads;

  /// No description provided for @homeVolunteers.
  ///
  /// In en, this message translates to:
  /// **'Volunteers and settings'**
  String get homeVolunteers;

  /// No description provided for @homeUploadsAllSent.
  ///
  /// In en, this message translates to:
  /// **'All sent'**
  String get homeUploadsAllSent;

  /// No description provided for @homeUploadsWaiting.
  ///
  /// In en, this message translates to:
  /// **'{count} waiting to upload'**
  String homeUploadsWaiting(int count);

  /// No description provided for @homeUploadsRefused.
  ///
  /// In en, this message translates to:
  /// **'{count} refused by the server'**
  String homeUploadsRefused(int count);

  /// No description provided for @homeUploadsRevoked.
  ///
  /// In en, this message translates to:
  /// **'The server stopped this phone uploading'**
  String get homeUploadsRevoked;

  /// No description provided for @uploadsWaiting.
  ///
  /// In en, this message translates to:
  /// **'{count} waiting'**
  String uploadsWaiting(int count);

  /// No description provided for @uploadsUploaded.
  ///
  /// In en, this message translates to:
  /// **'{count} uploaded'**
  String uploadsUploaded(int count);

  /// No description provided for @uploadsRefused.
  ///
  /// In en, this message translates to:
  /// **'{count} refused'**
  String uploadsRefused(int count);

  /// No description provided for @uploadsStayOnPhone.
  ///
  /// In en, this message translates to:
  /// **'{count} {count, plural, =1{stays} other{stay}} on this phone'**
  String uploadsStayOnPhone(int count);

  /// No description provided for @uploadsStaysOnPhone.
  ///
  /// In en, this message translates to:
  /// **'{speaker} · Phrasebook only, so it stays on this phone.'**
  String uploadsStaysOnPhone(String speaker);

  /// No description provided for @uploadsNow.
  ///
  /// In en, this message translates to:
  /// **'Upload now'**
  String get uploadsNow;

  /// No description provided for @uploadsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing recorded yet.'**
  String get uploadsEmpty;

  /// No description provided for @uploadsRefusedBecause.
  ///
  /// In en, this message translates to:
  /// **'{speaker} · {reason}'**
  String uploadsRefusedBecause(String speaker, String reason);

  /// No description provided for @refusalOwnedElsewhere.
  ///
  /// In en, this message translates to:
  /// **'Another phone sent this speaker first.'**
  String get refusalOwnedElsewhere;

  /// No description provided for @refusalConsent.
  ///
  /// In en, this message translates to:
  /// **'The server found no consent for this.'**
  String get refusalConsent;

  /// No description provided for @refusalAudio.
  ///
  /// In en, this message translates to:
  /// **'The audio is damaged or missing.'**
  String get refusalAudio;

  /// No description provided for @refusalTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Too large for the server.'**
  String get refusalTooLarge;

  /// No description provided for @refusalImmutable.
  ///
  /// In en, this message translates to:
  /// **'Changed in a way the server does not accept.'**
  String get refusalImmutable;

  /// No description provided for @refusalOther.
  ///
  /// In en, this message translates to:
  /// **'Refused by the server ({code}).'**
  String refusalOther(String code);

  /// No description provided for @pictureBird.
  ///
  /// In en, this message translates to:
  /// **'Bird'**
  String get pictureBird;

  /// No description provided for @pictureFish.
  ///
  /// In en, this message translates to:
  /// **'Fish'**
  String get pictureFish;

  /// No description provided for @pictureTree.
  ///
  /// In en, this message translates to:
  /// **'Tree'**
  String get pictureTree;

  /// No description provided for @pictureFlower.
  ///
  /// In en, this message translates to:
  /// **'Flower'**
  String get pictureFlower;

  /// No description provided for @pictureMoon.
  ///
  /// In en, this message translates to:
  /// **'Moon'**
  String get pictureMoon;

  /// No description provided for @pictureSun.
  ///
  /// In en, this message translates to:
  /// **'Sun'**
  String get pictureSun;

  /// No description provided for @pictureStar.
  ///
  /// In en, this message translates to:
  /// **'Star'**
  String get pictureStar;

  /// No description provided for @pictureLeaf.
  ///
  /// In en, this message translates to:
  /// **'Leaf'**
  String get pictureLeaf;

  /// No description provided for @pictureButterfly.
  ///
  /// In en, this message translates to:
  /// **'Butterfly'**
  String get pictureButterfly;

  /// No description provided for @pictureElephant.
  ///
  /// In en, this message translates to:
  /// **'Elephant'**
  String get pictureElephant;

  /// No description provided for @pictureTurtle.
  ///
  /// In en, this message translates to:
  /// **'Turtle'**
  String get pictureTurtle;

  /// No description provided for @pictureRabbit.
  ///
  /// In en, this message translates to:
  /// **'Rabbit'**
  String get pictureRabbit;

  /// No description provided for @pictureCat.
  ///
  /// In en, this message translates to:
  /// **'Cat'**
  String get pictureCat;

  /// No description provided for @pictureDog.
  ///
  /// In en, this message translates to:
  /// **'Dog'**
  String get pictureDog;

  /// No description provided for @pictureHorse.
  ///
  /// In en, this message translates to:
  /// **'Horse'**
  String get pictureHorse;

  /// No description provided for @pictureBuffalo.
  ///
  /// In en, this message translates to:
  /// **'Buffalo'**
  String get pictureBuffalo;

  /// No description provided for @pictureRooster.
  ///
  /// In en, this message translates to:
  /// **'Rooster'**
  String get pictureRooster;

  /// No description provided for @pictureFrog.
  ///
  /// In en, this message translates to:
  /// **'Frog'**
  String get pictureFrog;

  /// No description provided for @pictureMountain.
  ///
  /// In en, this message translates to:
  /// **'Mountain'**
  String get pictureMountain;

  /// No description provided for @pictureRainbow.
  ///
  /// In en, this message translates to:
  /// **'Rainbow'**
  String get pictureRainbow;

  /// No description provided for @pictureRice.
  ///
  /// In en, this message translates to:
  /// **'Rice'**
  String get pictureRice;

  /// No description provided for @pictureBanana.
  ///
  /// In en, this message translates to:
  /// **'Banana'**
  String get pictureBanana;

  /// No description provided for @pictureMango.
  ///
  /// In en, this message translates to:
  /// **'Mango'**
  String get pictureMango;

  /// No description provided for @pictureCorn.
  ///
  /// In en, this message translates to:
  /// **'Corn'**
  String get pictureCorn;

  /// No description provided for @colourDarkBlue.
  ///
  /// In en, this message translates to:
  /// **'Dark blue'**
  String get colourDarkBlue;

  /// No description provided for @colourPurple.
  ///
  /// In en, this message translates to:
  /// **'Purple'**
  String get colourPurple;

  /// No description provided for @colourRed.
  ///
  /// In en, this message translates to:
  /// **'Red'**
  String get colourRed;

  /// No description provided for @colourOrange.
  ///
  /// In en, this message translates to:
  /// **'Orange'**
  String get colourOrange;

  /// No description provided for @colourTurquoise.
  ///
  /// In en, this message translates to:
  /// **'Turquoise'**
  String get colourTurquoise;

  /// No description provided for @colourPaleYellow.
  ///
  /// In en, this message translates to:
  /// **'Pale yellow'**
  String get colourPaleYellow;

  /// A speaker's picture and the colour behind it, as a screen reader says them.
  ///
  /// In en, this message translates to:
  /// **'{picture}, {colour}'**
  String speakerPicture(String picture, String colour);

  /// No description provided for @changePicture.
  ///
  /// In en, this message translates to:
  /// **'Change picture'**
  String get changePicture;

  /// No description provided for @choosePicture.
  ///
  /// In en, this message translates to:
  /// **'Choose a picture and a colour. They show beside the number, to find it by.'**
  String get choosePicture;

  /// No description provided for @addLanguageTitle.
  ///
  /// In en, this message translates to:
  /// **'Add a language'**
  String get addLanguageTitle;

  /// No description provided for @addLanguageBody.
  ///
  /// In en, this message translates to:
  /// **'Scan the code an organiser shows you, or paste the link or join code they sent you.'**
  String get addLanguageBody;

  /// No description provided for @addLanguagePasteHint.
  ///
  /// In en, this message translates to:
  /// **'Link or join code'**
  String get addLanguagePasteHint;

  /// No description provided for @addLanguageAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addLanguageAdd;

  /// No description provided for @addLanguageTooNew.
  ///
  /// In en, this message translates to:
  /// **'Update the app to use this language.'**
  String get addLanguageTooNew;

  /// No description provided for @addLanguageRefused.
  ///
  /// In en, this message translates to:
  /// **'A file of this language was not as it should be, so nothing was kept. Try again, or tell whoever gave you the link.'**
  String get addLanguageRefused;

  /// No description provided for @addLanguageMoved.
  ///
  /// In en, this message translates to:
  /// **'That address has moved. Ask whoever gave you the link for the new one.'**
  String get addLanguageMoved;

  /// No description provided for @addLanguageUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the language\'s address. Check the connection and try again.'**
  String get addLanguageUnreachable;

  /// No description provided for @addLanguageNoPack.
  ///
  /// In en, this message translates to:
  /// **'This server publishes no language yet. Ask the data holder who runs it to publish one.'**
  String get addLanguageNoPack;

  /// No description provided for @addLanguageAlreadyJoined.
  ///
  /// In en, this message translates to:
  /// **'This language has already joined {server}, so it was not joined again. To join another server, leave that one first in Settings, Server.'**
  String addLanguageAlreadyJoined(String server);

  /// No description provided for @addLanguageNotUnderstood.
  ///
  /// In en, this message translates to:
  /// **'That is not a language link or join code.'**
  String get addLanguageNotUnderstood;

  /// No description provided for @addLanguageInvalid.
  ///
  /// In en, this message translates to:
  /// **'This language cannot be used: {reason}'**
  String addLanguageInvalid(String reason);

  /// No description provided for @addLanguageAlreadyInstalled.
  ///
  /// In en, this message translates to:
  /// **'{language} is already installed, from {server}.'**
  String addLanguageAlreadyInstalled(String language, String server);

  /// No description provided for @addLanguageReplaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace {language}?'**
  String addLanguageReplaceTitle(String language);

  /// No description provided for @addLanguageReplaceBody.
  ///
  /// In en, this message translates to:
  /// **'{language} on this phone no longer opens. Replace it with the one from {server}? Its recordings stay on the phone.'**
  String addLanguageReplaceBody(String language, String server);

  /// No description provided for @addLanguageReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get addLanguageReplace;

  /// No description provided for @updateOnMobileData.
  ///
  /// In en, this message translates to:
  /// **'Download language updates on mobile data'**
  String get updateOnMobileData;

  /// No description provided for @updateOnMobileDataHint.
  ///
  /// In en, this message translates to:
  /// **'When off, new versions of a language download only on Wi-Fi without a data limit.'**
  String get updateOnMobileDataHint;

  /// No description provided for @addLanguageNotReplaced.
  ///
  /// In en, this message translates to:
  /// **'{server} now publishes {language}, a different language, so nothing was replaced.'**
  String addLanguageNotReplaced(String server, String language);

  /// No description provided for @addLanguageReplaceOnlyFrom.
  ///
  /// In en, this message translates to:
  /// **'{language} on this phone no longer opens, and this address cannot replace it. {server}, the server it has joined, may.'**
  String addLanguageReplaceOnlyFrom(String language, String server);

  /// No description provided for @addLanguageReplaceNotJoined.
  ///
  /// In en, this message translates to:
  /// **'{language} on this phone no longer opens, and this address cannot replace it.'**
  String addLanguageReplaceNotJoined(String language);

  /// No description provided for @consentExplanationFrom.
  ///
  /// In en, this message translates to:
  /// **'From {address}'**
  String consentExplanationFrom(String address);

  /// No description provided for @packUpdated.
  ///
  /// In en, this message translates to:
  /// **'{name} was updated to version {version}'**
  String packUpdated(String name, String version);
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
