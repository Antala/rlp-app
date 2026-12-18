import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/collection_store.dart';
import 'package:rlp_app/data/export.dart';
import 'package:rlp_app/data/speaker_picture_store.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/speaker.dart';
import 'package:rlp_app/domain/speaker_picture.dart';
import 'package:rlp_app/domain/upload_item.dart';
import 'package:rlp_app/domain/validation.dart';

import '../support/wav_fixture.dart';

final today = CalendarDate(2026, 12, 14);

Speaker speaker(String id, {bool consentAudio = false, Set<ConsentScope> scopes = const {ConsentScope.training}}) =>
    Speaker(
      id: id,
      variety: 'eky',
      scopes: scopes,
      hasConsentAudio: consentAudio,
      consentedOn: today,
      consentVersion: 'demo-1',
    );

Recording recording(String id, String speakerId) => Recording(
  id: id,
  language: 'eky',
  script: 'Kali',
  text: '',
  textStatus: TextStatus.none,
  english: null,
  mode: RecordingMode.free,
  promptId: null,
  speaker: speakerId,
  durationSeconds: 1,
  recordedOn: today,
  appVersion: '1.0.0',
);

List<Map<String, dynamic>> jsonLines(Archive archive, String name) {
  final content = utf8.decode(archive.findFile(name)!.readBytes()!);
  return const LineSplitter().convert(content).map((line) => jsonDecode(line) as Map<String, dynamic>).toList();
}

void main() {
  late Directory root;
  late Directory scratch;
  late CollectionStore store;

  Future<File> wav(String name) => File('${scratch.path}/$name.wav').writeAsBytes(silentWav());

  Future<Archive> export() async {
    final zip = File('${scratch.path}/export.zip');
    await writeExport(store, zip, on: today);
    return ZipDecoder().decodeBytes(zip.readAsBytesSync());
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('store');
    scratch = await Directory.systemTemp.createTemp('scratch');
    store = await CollectionStore.open(root);

    await store.registerSpeaker(speaker('spk-000001', consentAudio: true), consentAudio: await wav('c1'));
    await store.registerSpeaker(speaker('spk-000002', consentAudio: true), consentAudio: await wav('c2'));
    await store.registerSpeaker(speaker('spk-000003'));
    await store.addRecording(recording('r1', 'spk-000001'), await wav('a'));
    await store.addRecording(recording('r2', 'spk-000002'), await wav('b'));
    await store.addValidation(
      const Validation(recording: 'r1', validator: 'spk-000003', verdict: Verdict.ok, correctedText: 'ꤊꤢ'),
    );
    await store.withdraw('spk-000002');
  });

  tearDown(() async {
    await root.delete(recursive: true);
    await scratch.delete(recursive: true);
  });

  test('holds exactly the agreed files', () async {
    final archive = await export();
    expect(archive.files.where((file) => file.isFile).map((file) => file.name).toSet(), {
      'manifest.jsonl',
      'speakers.jsonl',
      'validations.jsonl',
      'audio/r1.wav',
      'consent/spk-000001.wav',
    });
  });

  test('holds no speaker\'s picture', () async {
    final pictures = await SpeakerPictureStore.open(File('${root.path}/pictures.json'), speakers: {'spk-000001'});
    await pictures.choose('spk-000001', (picture: SpeakerPicture.rooster, colour: SpeakerColour.purple));

    final archive = await export();
    expect(archive.findFile('pictures.json'), isNull);
    for (final file in archive.files.where((file) => file.isFile && !file.name.endsWith('.wav'))) {
      expect(
        utf8.decode(file.readBytes()!),
        isNot(matches(RegExp('picture|colour|rooster|purple'))),
        reason: file.name,
      );
    }
  });

  test('manifest lines carry exactly the manifest fields', () async {
    final manifest = jsonLines(await export(), 'manifest.jsonl');
    expect(manifest.single.keys.toSet(), {
      'id',
      'audio',
      'language',
      'script',
      'text',
      'text_status',
      'english',
      'mode',
      'prompt_id',
      'speaker',
      'duration_s',
      'sample_rate',
      'recorded_on',
      'app_version',
    });
    expect(manifest.single['audio'], 'audio/r1.wav');
    expect(manifest.single['sample_rate'], 16000);
    expect(manifest.single['recorded_on'], '2026-12-14');
    expect(manifest.single['text'], '');
    expect(manifest.single['text_status'], 'none');
  });

  test('speakers lines carry exactly the speaker fields and list the withdrawn', () async {
    final speakers = jsonLines(await export(), 'speakers.jsonl');
    for (final line in speakers) {
      expect(line.keys.toSet(), {
        'speaker',
        'variety',
        'scopes',
        'consent_audio',
        'consented_on',
        'consent_version',
        'withdrawn',
      });
    }
    expect(speakers.first['consent_version'], 'demo-1');
    expect(speakers.length, 3);
    final withdrawn = speakers.singleWhere((line) => line['speaker'] == 'spk-000002');
    expect(withdrawn['withdrawn'], isTrue);
    expect(withdrawn['consent_audio'], isNull);
  });

  test('validations lines carry exactly the validation fields', () async {
    final validations = jsonLines(await export(), 'validations.jsonl');
    expect(validations.single, {'recording': 'r1', 'validator': 'spk-000003', 'verdict': 'ok', 'corrected_text': 'ꤊꤢ'});
  });

  test('stamps every entry with the export date only, never a time', () async {
    final archive = await export();
    for (final file in archive.files) {
      final modified = DateTime.fromMillisecondsSinceEpoch(file.lastModTime * 1000);
      expect([modified.hour, modified.minute, modified.second], [0, 0, 0], reason: file.name);
    }
  });

  test('leaves out everything of a speaker who allowed only the phrasebook', () async {
    await store.registerSpeaker(
      speaker('spk-000004', consentAudio: true, scopes: {ConsentScope.phrasebook}),
      consentAudio: await wav('c4'),
    );
    await store.addRecording(recording('r4', 'spk-000004'), await wav('d'));

    final archive = await export();
    final names = archive.files.map((file) => file.name).toSet();
    expect(names, isNot(contains('audio/r4.wav')));
    expect(names, isNot(contains('consent/spk-000004.wav')));
    expect(jsonLines(archive, 'speakers.jsonl').map((line) => line['speaker']), isNot(contains('spk-000004')));
    expect(jsonLines(archive, 'manifest.jsonl').map((line) => line['speaker']), isNot(contains('spk-000004')));
  });

  test('carries the withdrawal of a speaker who allowed only the phrasebook', () async {
    await store.registerSpeaker(speaker('spk-000004', scopes: {ConsentScope.phrasebook}));
    await store.addRecording(recording('r4', 'spk-000004'), await wav('d'));
    await store.withdraw('spk-000004');

    final archive = await export();
    final withdrawn = jsonLines(archive, 'speakers.jsonl').singleWhere((line) => line['speaker'] == 'spk-000004');
    expect(withdrawn['withdrawn'], isTrue);
    expect(withdrawn['scopes'], isEmpty);
    expect(jsonLines(archive, 'manifest.jsonl').map((line) => line['speaker']), isNot(contains('spk-000004')));
  });

  group('plan', () {
    test('exports a speaker who allowed training or share, and leaves out one who allowed only the phrasebook', () {
      final plan = ExportPlan.from(
        speakers: [
          speaker('spk-000001', consentAudio: true),
          speaker('spk-000002', consentAudio: true, scopes: {ConsentScope.share}),
          speaker('spk-000003', consentAudio: true, scopes: {ConsentScope.phrasebook}),
        ],
        recordings: [recording('r1', 'spk-000001'), recording('r2', 'spk-000002'), recording('r3', 'spk-000003')],
        validations: const [],
      );
      expect(plan.speakers.map((s) => s.id), ['spk-000001', 'spk-000002']);
      expect(plan.recordings.map((r) => r.id), ['r1', 'r2']);
      expect(plan.consentAudioSpeakers, ['spk-000001', 'spk-000002']);
    });

    test('leaves out a check unless both its checker and the speaker checked may leave the phone', () {
      final plan = ExportPlan.from(
        speakers: [
          speaker('spk-000001'),
          speaker('spk-000002'),
          speaker('spk-000003', scopes: {ConsentScope.phrasebook}),
        ],
        recordings: [recording('r1', 'spk-000001'), recording('r3', 'spk-000003')],
        validations: const [
          Validation(recording: 'r1', validator: 'spk-000002', verdict: Verdict.ok, correctedText: null),
          Validation(recording: 'r1', validator: 'spk-000003', verdict: Verdict.ok, correctedText: null),
          Validation(recording: 'r3', validator: 'spk-000001', verdict: Verdict.ok, correctedText: null),
        ],
      );
      expect(plan.validations.map((v) => v.validator), ['spk-000002']);
    });

    test('holds the same speakers, recordings and checks as an upload, besides withdrawals', () {
      Validation check(String recordingId, String checkerId) =>
          Validation(recording: recordingId, validator: checkerId, verdict: Verdict.bad, correctedText: null);
      final speakers = [
        speaker('spk-000001', consentAudio: true),
        speaker('spk-000002', scopes: {ConsentScope.share}),
        speaker('spk-000003', consentAudio: true, scopes: {ConsentScope.phrasebook}),
        speaker('spk-000004').withdraw(),
        speaker('spk-000005', scopes: {ConsentScope.phrasebook}).withdraw(),
      ];
      final recordings = [
        recording('r1', 'spk-000001'),
        recording('r2', 'spk-000002'),
        recording('r3', 'spk-000003'),
        recording('r4', 'spk-000004'),
      ];
      final validations = [
        check('r1', 'spk-000002'),
        check('r2', 'spk-000001'),
        check('r1', 'spk-000003'),
        check('r3', 'spk-000001'),
        check('r1', 'spk-000004'),
        check('r4', 'spk-000002'),
      ];

      final plan = ExportPlan.from(speakers: speakers, recordings: recordings, validations: validations);
      final items = uploadItems(
        speakers: speakers,
        recordings: recordings,
        validations: validations,
        sentSpeakers: const {},
      );

      expect(
        [
          for (final speaker in plan.speakers)
            if (!speaker.withdrawn) speaker,
        ],
        [for (final item in items.whereType<SpeakerUpload>()) item.speaker],
      );
      expect(plan.recordings, [for (final item in items.whereType<RecordingUpload>()) item.recording]);
      expect(plan.validations, [for (final item in items.whereType<ValidationUpload>()) item.validation]);
      expect(plan.consentAudioSpeakers, [for (final item in items.whereType<ConsentAudioUpload>()) item.speaker.id]);
      expect(plan.speakers.map((speaker) => speaker.id), ['spk-000001', 'spk-000002', 'spk-000004', 'spk-000005']);
      expect(plan.validations, [check('r1', 'spk-000002'), check('r2', 'spk-000001')]);
    });

    test('excludes a withdrawn speaker\'s recordings even if they are still listed', () {
      final plan = ExportPlan.from(
        speakers: [speaker('spk-000001').withdraw(), speaker('spk-000003')],
        recordings: [recording('r1', 'spk-000001'), recording('r3', 'spk-000003')],
        validations: const [
          Validation(recording: 'r1', validator: 'spk-000003', verdict: Verdict.ok, correctedText: null),
          Validation(recording: 'r3', validator: 'spk-000001', verdict: Verdict.ok, correctedText: null),
        ],
      );
      expect(plan.recordings.map((r) => r.id), ['r3']);
      expect(plan.validations, isEmpty);
      expect(plan.consentAudioSpeakers, isEmpty);
    });
  });
}
