import 'language_pack.dart';
import 'recording.dart';
import 'speaker.dart';
import 'validation.dart';

/// Whether a speaker who agreed to [scopes] may be registered: a recording
/// nobody may use for anything must never be made.
bool mayRegister(Set<ConsentScope> scopes) => scopes.isNotEmpty;

/// Whether a speaker may be registered under [explanation]: one the
/// community has not agreed may be used only in a [debug] build.
bool mayRegisterUnder(ConsentExplanation explanation, {required bool debug}) => !explanation.placeholder || debug;

/// Whether [speaker] may be recorded: registered, not withdrawn, and agreed to
/// at least one use.
bool mayRecord(Speaker? speaker) => speaker != null && !speaker.withdrawn && mayRegister(speaker.scopes);

/// Recordings of [promptId] that may be played to others in the phrasebook.
List<Recording> phrasebookRecordings({
  required String promptId,
  required Iterable<Recording> recordings,
  required Map<String, Speaker> speakers,
}) => [
  for (final recording in recordings)
    if (recording.promptId == promptId && (speakers[recording.speaker]?.allows(ConsentScope.phrasebook) ?? false))
      recording,
];

/// The manifest language for a speaker of [variety].
String recordingLanguage(String variety, List<String> packLanguageCodes) =>
    packLanguageCodes.contains(variety) ? variety : 'und';

/// Whether another speaker may listen to and check [speaker]'s recordings,
/// which serves training, so needs that scope.
bool mayValidate(Speaker? speaker) => speaker?.allows(ConsentScope.training) ?? false;

/// Whether [speaker], their recordings, spoken consent and checks may go to
/// the server, which serves training and sharing: a speaker who allowed only
/// the phrasebook stays on the phone.
bool mayUpload(Speaker? speaker) =>
    (speaker?.allows(ConsentScope.training) ?? false) || (speaker?.allows(ConsentScope.share) ?? false);

/// Whether [speaker] may check others' recordings: only one [mayUpload] lets
/// go, since a check that stays on the phone would leave a recording marked
/// bad looking unchecked to every export and upload.
bool mayCheck(Speaker? speaker) => mayUpload(speaker);

/// What of a collection may leave the phone, by upload or by export: the
/// speakers [mayUpload] lets go with their recordings, and each check whose
/// checker and checked speaker it both lets go.
({List<Speaker> speakers, List<Recording> recordings, List<Validation> validations}) outgoing({
  required List<Speaker> speakers,
  required List<Recording> recordings,
  required List<Validation> validations,
}) {
  final leaving = [
    for (final speaker in speakers)
      if (mayUpload(speaker)) speaker,
  ];
  final leavingIds = {for (final speaker in leaving) speaker.id};
  final speakerOf = {for (final recording in recordings) recording.id: recording.speaker};
  return (
    speakers: leaving,
    recordings: [
      for (final recording in recordings)
        if (leavingIds.contains(recording.speaker)) recording,
    ],
    validations: [
      for (final validation in validations)
        if (leavingIds.contains(validation.validator) && leavingIds.contains(speakerOf[validation.recording]))
          validation,
    ],
  );
}
