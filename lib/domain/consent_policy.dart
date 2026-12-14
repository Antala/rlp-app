import 'recording.dart';
import 'speaker.dart';

/// Whether [speaker] may be recorded: registered and not withdrawn.
bool mayRecord(Speaker? speaker) => speaker != null && !speaker.withdrawn;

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
