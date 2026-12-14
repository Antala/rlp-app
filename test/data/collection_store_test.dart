import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/collection_store.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/speaker.dart';
import 'package:rlp_app/domain/validation.dart';

import '../support/wav_fixture.dart';

final today = CalendarDate(2026, 12, 14);

Speaker speaker(String id, {bool consentAudio = false}) => Speaker(
  id: id,
  variety: 'kyu',
  scopes: {ConsentScope.phrasebook, ConsentScope.training},
  hasConsentAudio: consentAudio,
  consentedOn: today,
);

Recording recording(String id, String speakerId, {String text = 'ꤊꤢ'}) => Recording(
  id: id,
  language: 'kyu',
  script: 'Kali',
  text: text,
  textStatus: text.isEmpty ? TextStatus.none : TextStatus.transcribed,
  english: 'Hello',
  mode: RecordingMode.phrase,
  promptId: 'hello',
  speaker: speakerId,
  durationSeconds: 1,
  recordedOn: today,
  appVersion: '1.0.0',
);

void main() {
  late Directory root;
  late Directory scratch;
  late CollectionStore store;

  Future<File> wav(String name) => File('${scratch.path}/$name.wav').writeAsBytes(silentWav());

  setUp(() async {
    root = await Directory.systemTemp.createTemp('store');
    scratch = await Directory.systemTemp.createTemp('scratch');
    store = await CollectionStore.open(root);
  });

  tearDown(() async {
    await root.delete(recursive: true);
    await scratch.delete(recursive: true);
  });

  group('consent', () {
    test('refuses a recording from an unregistered speaker', () async {
      final audio = await wav('a');
      await expectLater(store.addRecording(recording('r1', 'spk-000001'), audio), throwsA(isA<ConsentException>()));
      expect(store.recordings, isEmpty);
      expect(Directory('${root.path}/audio').listSync(), isEmpty);
    });

    test('refuses a recording from a withdrawn speaker', () async {
      await store.registerSpeaker(speaker('spk-000001'));
      await store.withdraw('spk-000001');
      await expectLater(
        store.addRecording(recording('r1', 'spk-000001'), await wav('a')),
        throwsA(isA<ConsentException>()),
      );
    });

    test('refuses to register the same id twice', () async {
      await store.registerSpeaker(speaker('spk-000001'));
      await expectLater(store.registerSpeaker(speaker('spk-000001')), throwsStateError);
    });

    test('moves the consent audio into consent/<speaker>.wav', () async {
      await store.registerSpeaker(speaker('spk-000001', consentAudio: true), consentAudio: await wav('c'));
      expect(store.consentAudioFile('spk-000001').existsSync(), isTrue);
      expect(store.consentAudioFile('spk-000001').path, endsWith('consent/spk-000001.wav'));
    });

    test('requires consent audio exactly when the speaker says it has some', () async {
      await expectLater(store.registerSpeaker(speaker('spk-000001', consentAudio: true)), throwsArgumentError);
      await expectLater(
        store.registerSpeaker(speaker('spk-000002'), consentAudio: await wav('c')),
        throwsArgumentError,
      );
    });
  });

  group('recordings', () {
    test('moves the audio into audio/<id>.wav and lists the recording', () async {
      await store.registerSpeaker(speaker('spk-000001'));
      final audio = await wav('a');
      await store.addRecording(recording('r1', 'spk-000001'), audio);

      expect(audio.existsSync(), isFalse);
      expect(store.audioFile('r1').existsSync(), isTrue);
      expect(store.audioFile('r1').path, endsWith('audio/r1.wav'));
      expect(store.recordings.single.id, 'r1');
    });

    test('persist as inspectable JSONL that a new store reads back', () async {
      await store.registerSpeaker(speaker('spk-000001'));
      await store.addRecording(recording('r1', 'spk-000001'), await wav('a'));

      final lines = File('${root.path}/manifest.jsonl').readAsLinesSync();
      expect(jsonDecode(lines.single)['id'], 'r1');

      final reopened = await CollectionStore.open(root);
      expect(reopened.recordings, store.recordings);
      expect(reopened.speakers, store.speakers);
    });
  });

  group('validation', () {
    setUp(() async {
      await store.registerSpeaker(speaker('spk-000001'));
      await store.registerSpeaker(speaker('spk-000002'));
      await store.addRecording(recording('r1', 'spk-000001'), await wav('a'));
    });

    test('records the verdict and applies a correction to the recording', () async {
      await store.addValidation(
        const Validation(recording: 'r1', validator: 'spk-000002', verdict: Verdict.ok, correctedText: 'ꤊꤢꤧ'),
      );
      expect(store.validations.single.verdict, Verdict.ok);
      expect(store.recordings.single.text, 'ꤊꤢꤧ');
      expect(store.recordings.single.textStatus, TextStatus.validated);
    });

    test('refuses a speaker validating their own recording', () async {
      await expectLater(
        store.addValidation(
          const Validation(recording: 'r1', validator: 'spk-000001', verdict: Verdict.ok, correctedText: null),
        ),
        throwsArgumentError,
      );
    });

    test('refuses an unregistered validator', () async {
      await expectLater(
        store.addValidation(
          const Validation(recording: 'r1', validator: 'spk-999999', verdict: Verdict.ok, correctedText: null),
        ),
        throwsA(isA<ConsentException>()),
      );
    });

    test('lists recordings the validator may check', () async {
      expect(store.recordingsToValidate('spk-000002').map((r) => r.id), ['r1']);
      expect(store.recordingsToValidate('spk-000001'), isEmpty);
    });

    test('leaves out recordings already checked by that validator', () async {
      await store.addValidation(
        const Validation(recording: 'r1', validator: 'spk-000002', verdict: Verdict.bad, correctedText: null),
      );
      expect(store.recordingsToValidate('spk-000002'), isEmpty);
    });

    test('leaves out speakers who did not allow training', () async {
      await store.registerSpeaker(
        Speaker(
          id: 'spk-000003',
          variety: 'kyu',
          scopes: const {ConsentScope.phrasebook},
          hasConsentAudio: false,
          consentedOn: today,
        ),
      );
      await store.addRecording(recording('r3', 'spk-000003'), await wav('c'));
      expect(store.recordingsToValidate('spk-000002').map((r) => r.id), ['r1']);
    });
  });

  group('withdrawal', () {
    setUp(() async {
      await store.registerSpeaker(speaker('spk-000001', consentAudio: true), consentAudio: await wav('c'));
      await store.registerSpeaker(speaker('spk-000002'));
      await store.addRecording(recording('r1', 'spk-000001'), await wav('a'));
      await store.addRecording(recording('r2', 'spk-000002'), await wav('b'));
      await store.addValidation(
        const Validation(recording: 'r2', validator: 'spk-000001', verdict: Verdict.ok, correctedText: null),
      );
      await store.addValidation(
        const Validation(recording: 'r1', validator: 'spk-000002', verdict: Verdict.bad, correctedText: null),
      );
      await store.withdraw('spk-000001');
    });

    test('deletes the speaker\'s recordings and consent audio from the device', () {
      expect(store.audioFile('r1').existsSync(), isFalse);
      expect(store.consentAudioFile('spk-000001').existsSync(), isFalse);
      expect(store.recordings.map((r) => r.id), ['r2']);
      expect(store.audioFile('r2').existsSync(), isTrue);
    });

    test('drops validations by the speaker and of their recordings', () {
      expect(store.validations, isEmpty);
    });

    test('keeps the speaker listed as withdrawn', () async {
      final withdrawn = store.speaker('spk-000001')!;
      expect(withdrawn.withdrawn, isTrue);
      expect(withdrawn.hasConsentAudio, isFalse);
      final reopened = await CollectionStore.open(root);
      expect(reopened.speaker('spk-000001')!.withdrawn, isTrue);
    });

    test('of an unknown id fails', () async {
      await expectLater(store.withdraw('spk-abcdef'), throwsArgumentError);
    });
  });
}
