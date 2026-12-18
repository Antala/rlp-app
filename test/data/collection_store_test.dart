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

  test('a row of the wrong shape makes the collection unreadable', () async {
    for (final (name, row) in [
      (CollectionStore.speakersFileName, '[]'),
      (CollectionStore.speakersFileName, '{"id": "spk-0a1b2c"}'),
      (CollectionStore.manifestFileName, '{"id": 1}'),
      (CollectionStore.validationsFileName, '"made-up"'),
      (CollectionStore.validationsFileName, '{"recording": "r1", "validator": "spk-0a1b2c", "verdict": "maybe"}'),
    ]) {
      final collection = await Directory.systemTemp.createTemp('misshapen');
      await File('${collection.path}/$name').writeAsString('$row\n');
      await expectLater(CollectionStore.open(collection), throwsFormatException, reason: '$name: $row');
      await collection.delete(recursive: true);
    }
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

    test('refuses to register a speaker who agreed to no use', () async {
      final unconsented = Speaker(
        id: 'spk-000001',
        variety: 'kyu',
        scopes: const {},
        hasConsentAudio: false,
        consentedOn: today,
      );
      await expectLater(store.registerSpeaker(unconsented), throwsA(isA<ConsentException>()));
      expect(store.speakers, isEmpty);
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

    test('keeps the version of the explanation a speaker heard, and reads an older row as having none', () async {
      final heard = Speaker(
        id: 'spk-000001',
        variety: 'kyu',
        scopes: const {ConsentScope.training},
        hasConsentAudio: false,
        consentedOn: today,
        consentVersion: 'demo-1',
      );
      await store.registerSpeaker(heard);
      final older = speaker('spk-000002').toJson()..remove('consent_version');
      final speakers = File('${root.path}/${CollectionStore.speakersFileName}');
      await speakers.writeAsString('${await speakers.readAsString()}${jsonEncode(older)}\n');

      final reopened = await CollectionStore.open(root);
      expect(reopened.speaker('spk-000001')!.consentVersion, 'demo-1');
      expect(reopened.speaker('spk-000002')!.consentVersion, isNull);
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

    test('records the verdict and shows a correction without changing the recording', () async {
      await store.addValidation(
        const Validation(recording: 'r1', validator: 'spk-000002', verdict: Verdict.ok, correctedText: 'ꤊꤢꤧ'),
      );
      expect(store.validations.single.verdict, Verdict.ok);
      expect(store.recordings.single.text, 'ꤊꤢ');
      expect(store.recordings.single.textStatus, TextStatus.transcribed);
      expect(store.checkedRecordings.single.text, 'ꤊꤢꤧ');
      expect(store.checkedRecordings.single.textStatus, TextStatus.validated);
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

    test('refuses a checker who allowed only the phrasebook', () async {
      await store.registerSpeaker(
        Speaker(
          id: 'spk-000003',
          variety: 'kyu',
          scopes: const {ConsentScope.phrasebook},
          hasConsentAudio: false,
          consentedOn: today,
        ),
      );
      expect(store.recordingsToValidate('spk-000003'), isEmpty);
      await expectLater(
        store.addValidation(
          const Validation(recording: 'r1', validator: 'spk-000003', verdict: Verdict.bad, correctedText: null),
        ),
        throwsA(isA<ConsentException>()),
      );
      expect(store.validations, isEmpty);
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

  group('a checker who withdraws', () {
    setUp(() async {
      await store.registerSpeaker(speaker('spk-00000a'));
      await store.registerSpeaker(speaker('spk-00000b'));
      await store.addRecording(recording('r1', 'spk-00000a', text: 'ꤊꤢ'), await wav('a'));
    });

    test('leaves no correction of theirs in the recording', () async {
      await store.addValidation(
        const Validation(recording: 'r1', validator: 'spk-00000b', verdict: Verdict.bad, correctedText: 'ꤊꤢꤧ'),
      );
      await store.withdraw('spk-00000b');

      for (final opened in [store, await CollectionStore.open(root)]) {
        expect(opened.recordings.single.text, 'ꤊꤢ');
        expect(opened.recordings.single.textStatus, TextStatus.transcribed);
        expect(opened.checkedRecordings.single.text, 'ꤊꤢ');
        expect(opened.checkedRecordings.single.textStatus, TextStatus.transcribed);
      }
    });

    test('takes with them the oks given to their correction', () async {
      await store.registerSpeaker(speaker('spk-00000c'));
      await store.addValidation(
        const Validation(recording: 'r1', validator: 'spk-00000c', verdict: Verdict.bad, correctedText: 'ꤊꤢꤧ'),
      );
      await store.addValidation(
        const Validation(recording: 'r1', validator: 'spk-00000b', verdict: Verdict.ok, correctedText: null),
      );
      await store.withdraw('spk-00000c');

      expect(store.validations, isEmpty);
      expect(store.checkedRecordings.single.text, 'ꤊꤢ');
      expect(store.checkedRecordings.single.textStatus, TextStatus.transcribed);
      expect(store.recordingsToValidate('spk-00000b').map((recording) => recording.id), ['r1']);
    });

    test('keeps an ok given to a later correction by a checker still registered', () async {
      await store.registerSpeaker(speaker('spk-00000c'));
      await store.registerSpeaker(speaker('spk-00000d'));
      const kept = [
        Validation(recording: 'r1', validator: 'spk-00000d', verdict: Verdict.bad, correctedText: 'ꤋꤢ'),
        Validation(recording: 'r1', validator: 'spk-00000b', verdict: Verdict.ok, correctedText: null),
      ];
      await store.addValidation(
        const Validation(recording: 'r1', validator: 'spk-00000c', verdict: Verdict.bad, correctedText: 'ꤊꤢꤧ'),
      );
      for (final validation in kept) {
        await store.addValidation(validation);
      }
      await store.withdraw('spk-00000c');

      expect(store.validations, kept);
      expect(store.checkedRecordings.single.text, 'ꤋꤢ');
    });

    test('leaves no ok of theirs in the recording', () async {
      await store.addValidation(
        const Validation(recording: 'r1', validator: 'spk-00000b', verdict: Verdict.ok, correctedText: null),
      );
      await store.withdraw('spk-00000b');

      for (final opened in [store, await CollectionStore.open(root)]) {
        expect(opened.recordings.single.textStatus, TextStatus.transcribed);
        expect(opened.checkedRecordings.single.textStatus, TextStatus.transcribed);
      }
    });
  });

  group('opening', () {
    Future<File> stray(String path) async {
      final file = File('${root.path}/$path');
      await file.parent.create(recursive: true);
      return file.writeAsBytes(silentWav());
    }

    test('deletes audio the manifest does not list', () async {
      await store.registerSpeaker(speaker('spk-000001'));
      await store.addRecording(recording('r1', 'spk-000001'), await wav('a'));
      final orphan = await stray('audio/r-orphan.wav');

      await CollectionStore.open(root);

      expect(orphan.existsSync(), isFalse);
      expect(store.audioFile('r1').existsSync(), isTrue);
    });

    test('deletes consent audio of withdrawn, unknown and audio-less speakers', () async {
      await store.registerSpeaker(speaker('spk-000001', consentAudio: true), consentAudio: await wav('c'));
      await store.registerSpeaker(speaker('spk-000002'));
      await store.registerSpeaker(speaker('spk-000003'));
      await store.withdraw('spk-000003');
      final ofUnknown = await stray('consent/spk-999999.wav');
      final ofAudioLess = await stray('consent/spk-000002.wav');
      final ofWithdrawn = await stray('consent/spk-000003.wav');

      await CollectionStore.open(root);

      expect(ofUnknown.existsSync(), isFalse);
      expect(ofAudioLess.existsSync(), isFalse);
      expect(ofWithdrawn.existsSync(), isFalse);
      expect(store.consentAudioFile('spk-000001').existsSync(), isTrue);
    });

    test('finishes a withdrawal interrupted after the speaker was marked withdrawn', () async {
      await store.registerSpeaker(speaker('spk-000001'));
      await store.registerSpeaker(speaker('spk-000002'));
      await store.addRecording(recording('r1', 'spk-000001'), await wav('a'));
      await store.addRecording(recording('r2', 'spk-000002'), await wav('b'));
      await store.addValidation(
        const Validation(recording: 'r2', validator: 'spk-000001', verdict: Verdict.ok, correctedText: null),
      );
      final speakersFile = File('${root.path}/${CollectionStore.speakersFileName}');
      speakersFile.writeAsStringSync(encodeJsonLines([speaker('spk-000001').withdraw(), speaker('spk-000002')]));

      final reopened = await CollectionStore.open(root);

      expect(reopened.recordings.map((recording) => recording.id), ['r2']);
      expect(reopened.validations, isEmpty);
      expect(reopened.audioFile('r1').existsSync(), isFalse);
      expect(reopened.audioFile('r2').existsSync(), isTrue);
      final again = await CollectionStore.open(root);
      expect(again.recordings, reopened.recordings);
      expect(again.validations, isEmpty);
    });

    test('deletes temporary list files left by an interrupted write', () async {
      final leftover = File('${root.path}/${CollectionStore.manifestFileName}.1234.tmp')..writeAsStringSync('{}\n');

      await CollectionStore.open(root);

      expect(leftover.existsSync(), isFalse);
    });
  });

  group('concurrent changes', () {
    test('all succeed and leave the files matching the store', () async {
      await store.registerSpeaker(speaker('spk-000001', consentAudio: true), consentAudio: await wav('c'));
      await store.registerSpeaker(speaker('spk-000002'));
      await store.addRecording(recording('r0', 'spk-000001'), await wav('r0'));
      final clips = [for (var index = 1; index <= 20; index++) await wav('r$index')];

      await Future.wait(
        [
          for (var index = 1; index <= 20; index++)
            store.addRecording(recording('r$index', index.isEven ? 'spk-000001' : 'spk-000002'), clips[index - 1]),
          store.withdraw('spk-000001'),
          store.registerSpeaker(speaker('spk-000003')),
        ].map((change) => change.catchError((Object error) => error is ConsentException ? null : throw error)),
      );

      final reopened = await CollectionStore.open(root);
      expect(reopened.speakers, store.speakers);
      expect(reopened.recordings, store.recordings);
      expect(store.recordings.where((recording) => recording.speaker == 'spk-000001'), isEmpty);
      expect(store.recordings.where((recording) => recording.speaker == 'spk-000002'), hasLength(10));
      final audio = Directory('${root.path}/audio').listSync().map((entry) => entry.uri.pathSegments.last).toSet();
      expect(audio, {for (final recording in store.recordings) '${recording.id}.wav'});
      expect(Directory('${root.path}/consent').listSync(), isEmpty);
      expect(root.listSync().where((entry) => entry.path.endsWith('.tmp')), isEmpty);
    });
  });

  group('a list write that fails', () {
    // A read-only collection folder refuses the list's temporary file, as a full disk would.
    Future<void> lockLists() => Process.run('chmod', ['555', root.path]);
    Future<void> unlockLists() => Process.run('chmod', ['755', root.path]);

    tearDown(unlockLists);

    test('leaves a withdrawal undone, so it can be tried again', () async {
      await store.registerSpeaker(speaker('spk-000001'));
      await store.addRecording(recording('r1', 'spk-000001'), await wav('a'));

      await lockLists();
      await expectLater(store.withdraw('spk-000001'), throwsA(isA<FileSystemException>()));
      await unlockLists();

      expect(store.speaker('spk-000001')!.withdrawn, isFalse);
      await store.withdraw('spk-000001');
      final reopened = await CollectionStore.open(root);
      expect(reopened.speaker('spk-000001')!.withdrawn, isTrue);
      expect(reopened.recordings, isEmpty);
    });

    test('leaves a registration undone, with the consent audio where it was', () async {
      final consent = await wav('consent');

      await lockLists();
      await expectLater(
        store.registerSpeaker(speaker('spk-000001', consentAudio: true), consentAudio: consent),
        throwsA(isA<FileSystemException>()),
      );
      await unlockLists();

      expect(store.speaker('spk-000001'), isNull);
      expect(consent.existsSync(), isTrue);
      await store.registerSpeaker(speaker('spk-000001', consentAudio: true), consentAudio: consent);
      expect(store.consentAudioFile('spk-000001').existsSync(), isTrue);
    });

    test('leaves a recording unsaved, with its audio where it was', () async {
      await store.registerSpeaker(speaker('spk-000001'));
      final audio = await wav('a');

      await lockLists();
      await expectLater(store.addRecording(recording('r1', 'spk-000001'), audio), throwsA(isA<FileSystemException>()));
      await unlockLists();

      expect(store.recordings, isEmpty);
      expect(audio.existsSync(), isTrue);
      await store.addRecording(recording('r1', 'spk-000001'), audio);
      expect(store.recordings.single.id, 'r1');
    });
  });

  test('every change moves the revision on, and a refused one does not', () async {
    final seen = <int>[];
    store.revision.addListener(() => seen.add(store.revision.value));

    await store.registerSpeaker(speaker('spk-000001'));
    await store.registerSpeaker(speaker('spk-000002'));
    await store.addRecording(recording('r1', 'spk-000001'), await wav('a'));
    await expectLater(
      store.addRecording(recording('r2', 'spk-000009'), await wav('b')),
      throwsA(isA<ConsentException>()),
    );
    await store.addValidation(
      const Validation(recording: 'r1', validator: 'spk-000002', verdict: Verdict.ok, correctedText: null),
    );
    await store.withdraw('spk-000001');

    expect(seen, [1, 2, 3, 4, 5]);
  });
}
