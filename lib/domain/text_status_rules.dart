import 'recording.dart';
import 'speaker.dart';
import 'validation.dart';

/// The status of [text] as saved by the speaker or volunteer in [mode].
///
/// Saving is the human confirmation: machine transcription only pre-fills.
TextStatus statusForSavedText(RecordingMode mode, String text) {
  if (text.trim().isEmpty) {
    return TextStatus.none;
  }
  return mode == RecordingMode.read ? TextStatus.prompt : TextStatus.transcribed;
}

/// [recording] after [validation]: a correction replaces the text, and an ok
/// verdict confirms whatever text there is.
Recording applyValidation(Recording recording, Validation validation) {
  final correction = validation.correctedText?.trim() ?? '';
  if (correction.isNotEmpty) {
    return recording.copyWith(text: correction, textStatus: TextStatus.validated);
  }
  if (validation.verdict == Verdict.bad || recording.text.trim().isEmpty) {
    return recording;
  }
  return recording.copyWith(textStatus: TextStatus.validated);
}

/// [recordings] as they are shown and checked: each with the [validations]
/// of it by checkers still registered in [speakers] applied in order, so the
/// latest correction stands and an ok confirms the text before it.
List<Recording> applyChecks(
  Iterable<Recording> recordings,
  Iterable<Validation> validations,
  Map<String, Speaker> speakers,
) {
  final checked = {for (final recording in recordings) recording.id: recording};
  for (final validation in validations) {
    final recording = checked[validation.recording];
    final checker = speakers[validation.validator];
    if (recording == null || checker == null || checker.withdrawn) continue;
    checked[validation.recording] = applyValidation(recording, validation);
  }
  return checked.values.toList();
}
