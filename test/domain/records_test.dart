import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/speaker.dart';
import 'package:rlp_app/domain/validation.dart';

void main() {
  group('Speaker', () {
    final speaker = Speaker(
      id: 'spk-0abc01',
      variety: 'kyu',
      scopes: {ConsentScope.training, ConsentScope.phrasebook},
      hasConsentAudio: true,
      consentedOn: CalendarDate(2026, 12, 14),
      consentVersion: 'demo-1',
    );

    test('serialises to exactly the speakers.jsonl fields', () {
      expect(speaker.toJson(), {
        'speaker': 'spk-0abc01',
        'variety': 'kyu',
        'scopes': ['phrasebook', 'training'],
        'consent_audio': 'consent/spk-0abc01.wav',
        'consented_on': '2026-12-14',
        'consent_version': 'demo-1',
        'withdrawn': false,
      });
    });

    test('reads a row from before consent versions as having none', () {
      final row = speaker.toJson()..remove('consent_version');
      expect(Speaker.fromJson(row).consentVersion, isNull);
      expect(Speaker.fromJson(row).toJson()['consent_version'], isNull);
    });

    test('keeps the consent version through withdrawal', () {
      expect(speaker.withdraw().consentVersion, 'demo-1');
    });

    test('has no consent audio path without a recording', () {
      expect(speaker.copyWith(hasConsentAudio: false).toJson()['consent_audio'], isNull);
    });

    test('round-trips through JSON', () {
      expect(Speaker.fromJson(speaker.toJson()), speaker);
    });

    test('withdrawn reports no consent audio and no scopes', () {
      final withdrawn = speaker.withdraw();
      expect(withdrawn.withdrawn, isTrue);
      expect(withdrawn.hasConsentAudio, isFalse);
      expect(withdrawn.scopes, isEmpty);
    });
  });

  group('Recording', () {
    final recording = Recording(
      id: '2f1c6a1e-6a55-4d4c-8f5e-0d0f1a2b3c4d',
      language: 'kyu',
      script: 'Kali',
      text: '',
      textStatus: TextStatus.none,
      english: 'I need to see a doctor',
      mode: RecordingMode.phrase,
      promptId: 'need-doctor',
      speaker: 'spk-0abc01',
      durationSeconds: 2.5,
      recordedOn: CalendarDate(2026, 12, 14),
      appVersion: '1.0.0',
    );

    test('serialises to exactly the manifest.jsonl fields', () {
      expect(recording.toJson(), {
        'id': '2f1c6a1e-6a55-4d4c-8f5e-0d0f1a2b3c4d',
        'audio': 'audio/2f1c6a1e-6a55-4d4c-8f5e-0d0f1a2b3c4d.wav',
        'language': 'kyu',
        'script': 'Kali',
        'text': '',
        'text_status': 'none',
        'english': 'I need to see a doctor',
        'mode': 'phrase',
        'prompt_id': 'need-doctor',
        'speaker': 'spk-0abc01',
        'duration_s': 2.5,
        'sample_rate': 16000,
        'recorded_on': '2026-12-14',
        'app_version': '1.0.0',
      });
    });

    test('keeps duration a float even when whole', () {
      final json = recording.copyWith(durationSeconds: 3).toJson();
      expect(json['duration_s'], isA<double>());
    });

    test('round-trips through JSON', () {
      expect(Recording.fromJson(recording.toJson()), recording);
    });

    test('free speech has no english and no prompt', () {
      final free = recording.copyWith(mode: RecordingMode.free, english: null, promptId: null);
      expect(free.toJson()['english'], isNull);
      expect(free.toJson()['prompt_id'], isNull);
      expect(free.toJson().containsKey('english'), isTrue);
    });
  });

  group('Validation', () {
    test('serialises to exactly the validations.jsonl fields', () {
      const validation = Validation(
        recording: 'rec-1',
        validator: 'spk-111111',
        verdict: Verdict.ok,
        correctedText: null,
      );
      expect(validation.toJson(), {
        'recording': 'rec-1',
        'validator': 'spk-111111',
        'verdict': 'ok',
        'corrected_text': null,
      });
      expect(Validation.fromJson(validation.toJson()), validation);
    });
  });
}
