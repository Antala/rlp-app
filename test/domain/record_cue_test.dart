import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/record_cue.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/speaker.dart';

final speaker = Speaker(
  id: 'spk-0abc01',
  variety: 'other',
  scopes: const {ConsentScope.training},
  hasConsentAudio: false,
  consentedOn: CalendarDate(2026, 12, 1),
);

void main() {
  test('a read cue saves the displayed text as prompt text', () {
    const cue = RecordCue(mode: RecordingMode.read, english: 'Hello', promptId: 'hello', text: 'ꤊꤢ');
    final recording = cue.toRecording(
      id: 'r1',
      speaker: speaker,
      packLanguageCodes: const ['kyu'],
      script: 'Kali',
      typedText: 'ignored',
      durationSeconds: 2,
      recordedOn: CalendarDate(2026, 12, 14),
    );
    expect(recording.text, 'ꤊꤢ');
    expect(recording.textStatus, TextStatus.prompt);
    expect(recording.language, 'und');
    expect(recording.promptId, 'hello');
    expect(recording.appVersion, isNotEmpty);
  });

  test('a free cue saves typed text as transcribed, trimmed', () {
    const cue = RecordCue(mode: RecordingMode.free);
    final recording = cue.toRecording(
      id: 'r1',
      speaker: speaker.copyWith(),
      packLanguageCodes: const ['kyu', 'other-not-used'],
      script: 'Latn',
      typedText: '  hello ',
      durationSeconds: 2,
      recordedOn: CalendarDate(2026, 12, 14),
    );
    expect(recording.text, 'hello');
    expect(recording.textStatus, TextStatus.transcribed);
    expect(recording.english, isNull);
    expect(recording.speaker, 'spk-0abc01');
    expect(recording.recordedOn.toString(), '2026-12-14');
  });
}
