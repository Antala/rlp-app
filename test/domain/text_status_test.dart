import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/speaker.dart';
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

Validation validation(Verdict verdict, [String? corrected, String validator = 'spk-000002']) =>
    Validation(recording: 'r1', validator: validator, verdict: verdict, correctedText: corrected);

Speaker speaker(String id) => Speaker(
  id: id,
  variety: 'kyu',
  scopes: const {ConsentScope.training},
  hasConsentAudio: false,
  consentedOn: CalendarDate(2026, 12, 14),
);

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

  group('applyChecks', () {
    final speakers = {
      for (final id in ['spk-000001', 'spk-000002', 'spk-000003']) id: speaker(id),
    };

    test('leaves a recording nobody checked as it is', () {
      expect(applyChecks([recording()], [], speakers), [recording()]);
    });

    test('applies the latest check of a recording', () {
      final checked = applyChecks(
        [recording()],
        [validation(Verdict.ok, 'ꤊꤢꤧ'), validation(Verdict.bad, 'ꤋꤢ', 'spk-000003')],
        speakers,
      );
      expect(checked.single.text, 'ꤋꤢ');
      expect(checked.single.textStatus, TextStatus.validated);
    });

    test('an ok after a correction confirms the correction', () {
      final checked = applyChecks(
        [recording()],
        [validation(Verdict.bad, 'ꤊꤢꤧ'), validation(Verdict.ok, null, 'spk-000003')],
        speakers,
      );
      expect(checked.single.text, 'ꤊꤢꤧ');
      expect(checked.single.textStatus, TextStatus.validated);
    });

    test('skips checks by a withdrawn or unknown checker', () {
      final withdrawn = {...speakers, 'spk-000003': speaker('spk-000003').withdraw()};
      final checked = applyChecks(
        [recording()],
        [
          validation(Verdict.ok, 'ꤊꤢꤧ'),
          validation(Verdict.ok, 'ꤋꤢ', 'spk-000003'),
          validation(Verdict.ok, 'ꤌꤢ', 'spk-999999'),
        ],
        withdrawn,
      );
      expect(checked.single.text, 'ꤊꤢꤧ');
    });

    test('leaves the text and status alone when only a withdrawn checker said ok', () {
      final withdrawn = {...speakers, 'spk-000002': speaker('spk-000002').withdraw()};
      expect(applyChecks([recording()], [validation(Verdict.ok)], withdrawn), [recording()]);
    });

    test('applies a check only to the recording it names', () {
      final other = Recording.fromJson({...recording().toJson(), 'id': 'r2'});
      final checked = applyChecks([other, recording()], [validation(Verdict.ok, 'ꤊꤢꤧ')], speakers);
      expect(checked.map((recording) => recording.text), ['ꤊꤢ', 'ꤊꤢꤧ']);
    });
  });
}
