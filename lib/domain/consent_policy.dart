import 'recording.dart';
import 'speaker.dart';

/// Whether a speaker who agreed to [scopes] may be registered: a recording
/// nobody may use for anything must never be made.
bool mayRegister(Set<ConsentScope> scopes) => scopes.isNotEmpty;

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
