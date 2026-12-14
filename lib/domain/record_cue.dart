import 'app_version.dart';
import 'calendar_date.dart';
import 'consent_policy.dart';
import 'recording.dart';
import 'speaker.dart';
import 'text_status_rules.dart';

/// What the speaker is asked to say.
class RecordCue {
  const RecordCue({required this.mode, this.english, this.promptId, this.text});

  final RecordingMode mode;
  final String? english;
  final String? promptId;

  /// Text shown for the speaker to read aloud; only in read mode.
  final String? text;

  /// The recording made from this cue, with the text the person saved.
  Recording toRecording({
    required String id,
    required Speaker speaker,
    required List<String> packLanguageCodes,
    required String script,
    required String typedText,
    required double durationSeconds,
    required CalendarDate recordedOn,
  }) {
    final savedText = (mode == RecordingMode.read ? text ?? '' : typedText).trim();
    return Recording(
      id: id,
      language: recordingLanguage(speaker.variety, packLanguageCodes),
      script: script,
      text: savedText,
      textStatus: statusForSavedText(mode, savedText),
      english: english,
      mode: mode,
      promptId: promptId,
      speaker: speaker.id,
      durationSeconds: durationSeconds,
      recordedOn: recordedOn,
      appVersion: appVersion,
    );
  }
}
