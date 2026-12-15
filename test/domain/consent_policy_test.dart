import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/consent_policy.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/speaker.dart';
import 'package:rlp_app/domain/validation.dart';

Speaker speaker(String id, Set<ConsentScope> scopes, {bool withdrawn = false}) {
  final consented = Speaker(
    id: id,
    variety: 'kyu',
    scopes: scopes,
    hasConsentAudio: false,
    consentedOn: CalendarDate(2026, 12, 14),
  );
  return withdrawn ? consented.withdraw() : consented;
}

Recording recording(String id, String speakerId, {String? promptId = 'p1'}) => Recording(
  id: id,
  language: 'kyu',
  script: 'Kali',
  text: '',
  textStatus: TextStatus.none,
  english: 'Hello',
  mode: RecordingMode.phrase,
  promptId: promptId,
  speaker: speakerId,
  durationSeconds: 1,
  recordedOn: CalendarDate(2026, 12, 14),
  appVersion: '1.0.0',
);

void main() {
  group('mayRecord', () {
    test('needs a registered speaker', () {
      expect(mayRecord(null), isFalse);
    });

    test('refuses a withdrawn speaker', () {
      expect(mayRecord(speaker('spk-000001', {ConsentScope.training}, withdrawn: true)), isFalse);
    });

    test('allows a speaker who agreed to any one use', () {
      for (final scope in ConsentScope.values) {
        expect(mayRecord(speaker('spk-000001', {scope})), isTrue, reason: scope.name);
      }
    });

    test('refuses a speaker who agreed to no use', () {
      expect(mayRecord(speaker('spk-000001', {})), isFalse);
    });
  });

  group('mayRegisterUnder', () {
    const agreed = ConsentExplanation(version: 'v1', english: 'Agreed.');
    const placeholder = ConsentExplanation(version: 'p1', english: 'Not yet agreed.', placeholder: true);

    test('an agreed explanation allows registration in any build', () {
      expect(mayRegisterUnder(agreed, debug: false), isTrue);
      expect(mayRegisterUnder(agreed, debug: true), isTrue);
    });

    test('a placeholder allows registration only in a debug build', () {
      expect(mayRegisterUnder(placeholder, debug: false), isFalse);
      expect(mayRegisterUnder(placeholder, debug: true), isTrue);
    });
  });

  group('mayRegister', () {
    test('needs at least one consent choice', () {
      expect(mayRegister(const {}), isFalse);
      expect(mayRegister({ConsentScope.share}), isTrue);
    });
  });

  group('phrasebookRecordings', () {
    final speakers = {
      'spk-aaaaaa': speaker('spk-aaaaaa', {ConsentScope.phrasebook}),
      'spk-bbbbbb': speaker('spk-bbbbbb', {ConsentScope.training, ConsentScope.share}),
      'spk-cccccc': speaker('spk-cccccc', {ConsentScope.phrasebook}, withdrawn: true),
    };

    test('plays only speakers who allowed the phrasebook', () {
      final playable = phrasebookRecordings(
        promptId: 'p1',
        recordings: [
          recording('r1', 'spk-aaaaaa'),
          recording('r2', 'spk-bbbbbb'),
          recording('r3', 'spk-cccccc'),
          recording('r4', 'spk-unknown'),
        ],
        speakers: speakers,
      );
      expect(playable.map((recording) => recording.id), ['r1']);
    });

    test('plays only recordings of that prompt', () {
      final playable = phrasebookRecordings(
        promptId: 'p1',
        recordings: [
          recording('r1', 'spk-aaaaaa', promptId: 'p2'),
          recording('r2', 'spk-aaaaaa', promptId: null),
        ],
        speakers: speakers,
      );
      expect(playable, isEmpty);
    });
  });

  group('mayUpload', () {
    test('needs training or share', () {
      expect(mayUpload(speaker('spk-000001', {ConsentScope.training})), isTrue);
      expect(mayUpload(speaker('spk-000001', {ConsentScope.share})), isTrue);
      expect(mayUpload(speaker('spk-000001', {ConsentScope.phrasebook, ConsentScope.share})), isTrue);
    });

    test('keeps a phrasebook-only speaker on the phone', () {
      expect(mayUpload(speaker('spk-000001', {ConsentScope.phrasebook})), isFalse);
    });

    test('refuses a withdrawn or unknown speaker', () {
      expect(mayUpload(speaker('spk-000001', {ConsentScope.training}, withdrawn: true)), isFalse);
      expect(mayUpload(null), isFalse);
    });
  });

  group('mayValidate', () {
    test('lets others check a recording only when its speaker allowed training', () {
      expect(mayValidate(speaker('spk-000001', {ConsentScope.training})), isTrue);
      expect(mayValidate(speaker('spk-000001', {ConsentScope.phrasebook})), isFalse);
      expect(mayValidate(speaker('spk-000001', {ConsentScope.training}, withdrawn: true)), isFalse);
      expect(mayValidate(null), isFalse);
    });
  });

  group('mayCheck', () {
    test('lets a speaker check others only when they allowed training or share', () {
      expect(mayCheck(speaker('spk-000001', {ConsentScope.training})), isTrue);
      expect(mayCheck(speaker('spk-000001', {ConsentScope.share})), isTrue);
      expect(mayCheck(speaker('spk-000001', {ConsentScope.phrasebook})), isFalse);
      expect(mayCheck(speaker('spk-000001', {ConsentScope.training}, withdrawn: true)), isFalse);
      expect(mayCheck(null), isFalse);
    });
  });

  group('outgoing', () {
    Validation check(String recordingId, String checkerId) =>
        Validation(recording: recordingId, validator: checkerId, verdict: Verdict.bad, correctedText: null);

    final speakers = [
      speaker('spk-training', {ConsentScope.training}),
      speaker('spk-shared', {ConsentScope.share}),
      speaker('spk-phrasebook', {ConsentScope.phrasebook}),
      speaker('spk-withdrawn', {ConsentScope.training}, withdrawn: true),
    ];
    final recordings = [
      recording('r-training', 'spk-training'),
      recording('r-shared', 'spk-shared'),
      recording('r-phrasebook', 'spk-phrasebook'),
      recording('r-withdrawn', 'spk-withdrawn'),
    ];

    test('lets go only speakers who allowed training or share, with their recordings', () {
      final leaving = outgoing(speakers: speakers, recordings: recordings, validations: const []);
      expect(leaving.speakers.map((speaker) => speaker.id), ['spk-training', 'spk-shared']);
      expect(leaving.recordings.map((recording) => recording.id), ['r-training', 'r-shared']);
    });

    test('lets a check go only when its checker and the speaker checked both leave', () {
      final leaving = outgoing(
        speakers: speakers,
        recordings: recordings,
        validations: [
          check('r-training', 'spk-shared'),
          check('r-shared', 'spk-training'),
          check('r-phrasebook', 'spk-training'),
          check('r-training', 'spk-phrasebook'),
          check('r-withdrawn', 'spk-training'),
          check('r-training', 'spk-withdrawn'),
        ],
      );
      expect(leaving.validations, [check('r-training', 'spk-shared'), check('r-shared', 'spk-training')]);
    });
  });

  test('recordingLanguage uses the variety when the pack knows it', () {
    expect(recordingLanguage('eky', ['kyu', 'eky']), 'eky');
    expect(recordingLanguage('other', ['kyu', 'eky']), 'und');
    expect(recordingLanguage('unknown', ['kyu', 'eky']), 'und');
  });
}
