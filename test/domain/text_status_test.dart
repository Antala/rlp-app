import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/text_status_rules.dart';
import 'package:rlp_app/domain/validation.dart';

Recording recording({String text = 'ꤊꤢ', TextStatus status = TextStatus.transcribed}) => Recording(
  id: 'r1',
  language: 'kyu',
  script: 'Kali',
  text: text,
  textStatus: status,
  english: null,
  mode: RecordingMode.free,
  promptId: null,
  speaker: 'spk-000001',
  durationSeconds: 1,
  recordedOn: CalendarDate(2026, 12, 14),
  appVersion: '1.0.0',
);

Validation validation(Verdict verdict, [String? corrected]) =>
    Validation(recording: 'r1', validator: 'spk-000002', verdict: verdict, correctedText: corrected);

void main() {
  group('statusForSavedText', () {
    test('is none when there is no text', () {
      expect(statusForSavedText(RecordingMode.free, '  '), TextStatus.none);
      expect(statusForSavedText(RecordingMode.read, ''), TextStatus.none);
    });

    test('is prompt when the speaker read displayed text', () {
      expect(statusForSavedText(RecordingMode.read, 'ꤊꤢ'), TextStatus.prompt);
    });

    test('is transcribed when a person typed or confirmed the text', () {
      for (final mode in [RecordingMode.phrase, RecordingMode.free, RecordingMode.translate]) {
        expect(statusForSavedText(mode, 'ꤊꤢ'), TextStatus.transcribed, reason: mode.name);
      }
    });
  });

  group('applyValidation', () {
    test('ok marks existing text validated', () {
      final result = applyValidation(recording(), validation(Verdict.ok));
      expect(result.textStatus, TextStatus.validated);
      expect(result.text, 'ꤊꤢ');
    });

    test('ok on a recording without text leaves it without text', () {
      final result = applyValidation(recording(text: '', status: TextStatus.none), validation(Verdict.ok));
      expect(result.textStatus, TextStatus.none);
    });

    test('a correction replaces the text and validates it', () {
      final result = applyValidation(recording(), validation(Verdict.ok, 'ꤊꤢꤧ'));
      expect(result.text, 'ꤊꤢꤧ');
      expect(result.textStatus, TextStatus.validated);
    });

    test('bad without a correction leaves the text alone', () {
      final original = recording();
      expect(applyValidation(original, validation(Verdict.bad)), original);
    });

    test('a blank correction counts as no correction', () {
      final original = recording();
      expect(applyValidation(original, validation(Verdict.bad, ' ')), original);
    });
  });
}
