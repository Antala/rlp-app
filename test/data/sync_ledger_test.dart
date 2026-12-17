import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/collection_store.dart';
import 'package:rlp_app/data/sync_ledger.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/speaker.dart';
import 'package:rlp_app/domain/validation.dart';

import '../support/wav_fixture.dart';

final today = CalendarDate(2026, 12, 14);
final server = Uri.parse('https://rlp.example');

Speaker speaker(String id, {bool consentAudio = false}) =>
    Speaker(id: id, variety: 'kyu', scopes: {ConsentScope.training}, hasConsentAudio: consentAudio, consentedOn: today);

Recording recording(String id, String speakerId) => Recording(
  id: id,
  language: 'kyu',
  script: 'Kali',
  text: 'made-up words',
  textStatus: TextStatus.transcribed,
  english: 'Where is the bus stop?',
  mode: RecordingMode.phrase,
  promptId: 'bus-stop',
  speaker: speakerId,
  durationSeconds: 1,
  recordedOn: today,
  appVersion: '1.0.0',
);

const alice = 'spk-0a1b2c';
const bryn = 'spk-3d4e5f';
const cara = 'spk-6a7b8c';
const clip = '4f1c2b7e-0d3a-4c5e-9f6a-1b2c3d4e5f60';
const firstNumber = '0123456789abcdef0123456789abcdef';
const restoredNumber = 'fedcba9876543210fedcba9876543210';

void main() {
  late Directory root;
  late CollectionStore store;
  late SyncLedger ledger;

  File ledgerFile() => File('${root.path}/collection/sync.json');

  Future<File> wav(String name) => File('${root.path}/$name.wav').writeAsBytes(silentWav());

  List<String> pending() => [for (final item in pendingUploads(store, ledger)) item.key];

  setUp(() async {
    root = await Directory.systemTemp.createTemp('ledger');
    store = await CollectionStore.open(Directory('${root.path}/collection'));
    ledger = await SyncLedger.open(ledgerFile());
    await ledger.startOver(server);
  });

  tearDown(() => root.delete(recursive: true));

  Future<void> collect() async {
    await store.registerSpeaker(speaker(alice, consentAudio: true), consentAudio: await wav('consent'));
    await store.registerSpeaker(speaker(bryn));
    await store.registerSpeaker(speaker(cara));
    await store.addRecording(recording(clip, alice), await wav('clip'));
    await store.addValidation(
      const Validation(recording: clip, validator: bryn, verdict: Verdict.ok, correctedText: null),
    );
    await ledger.willSend(cara);
    await store.withdraw(cara);
  }

  Future<void> acknowledgeAll() async {
    for (final item in pendingUploads(store, ledger)) {
      await ledger.acknowledge(item);
    }
  }

  test('a file that does not hold a ledger is refused as unreadable', () async {
    final file = File('${root.path}/not-a-ledger.json');
    for (final text in [
      '[]',
      '{}',
      '{"server": 1, "acknowledged": {}, "refused": {}}',
      '{"restore_number": [], "acknowledged": {}, "refused": {}}',
      '{"sent_speakers": [1], "acknowledged": {}, "refused": {}}',
      '{"acknowledged": {"speakers/spk-0a1b2c": 1}, "refused": {}}',
      '{"acknowledged": {}, "refused": {"speakers/spk-0a1b2c": {"digest": "d"}}}',
    ]) {
      await file.writeAsString(text);
      await expectLater(SyncLedger.open(file), throwsFormatException, reason: text);
    }
  });

  test('a ledger without a server, restore number or sent speakers opens', () async {
    final file = File('${root.path}/older.json');
    await file.writeAsString('{"acknowledged": {}, "refused": {}}');
    final ledger = await SyncLedger.open(file);
    expect(ledger.server, isNull);
    expect(ledger.sentSpeakers, isEmpty);
  });

  test('everything is pending at first, in the order the device API asks for', () async {
    await collect();
    expect(pending(), [
      'speakers/$cara',
      'speakers/$alice',
      'speakers/$bryn',
      'recordings/$clip',
      'recordings/$clip/audio',
      'speakers/$alice/consent-audio',
      'validations/$clip/$bryn',
    ]);
  });

  test('nothing is pending once acknowledged, also after reopening', () async {
    await collect();
    await acknowledgeAll();
    expect(pending(), isEmpty);

    final reopened = await SyncLedger.open(ledgerFile());
    expect(pendingUploads(store, reopened), isEmpty);
    expect(reopened.server, server);
  });

  test('a corrected recording is pending again, and its audio is not', () async {
    await collect();
    await acknowledgeAll();
    await store.registerSpeaker(speaker('spk-999999'));
    await store.addValidation(
      const Validation(recording: clip, validator: 'spk-999999', verdict: Verdict.bad, correctedText: 'other words'),
    );

    expect(pending(), ['speakers/spk-999999', 'recordings/$clip', 'validations/$clip/spk-999999']);
  });

  test('a withdrawal is pending even after the speaker was acknowledged', () async {
    await collect();
    await acknowledgeAll();
    await store.withdraw(bryn);

    expect(pending(), ['speakers/$bryn']);
  });

  test('a withdrawal is pending only for a speaker sent to the server, also after reopening', () async {
    await store.registerSpeaker(speaker(alice));
    await store.registerSpeaker(speaker(bryn));
    await ledger.willSend(alice);
    await store.withdraw(alice);
    await store.withdraw(bryn);

    expect(pending(), ['speakers/$alice']);
    expect(pendingUploads(store, await SyncLedger.open(ledgerFile())).map((item) => item.key), ['speakers/$alice']);
  });

  test('a refused item waits for a change, keeping the reason', () async {
    await store.registerSpeaker(speaker(alice));
    final item = pendingUploads(store, ledger).single;
    await ledger.refuse(item, 'owned_elsewhere');

    expect(pending(), isEmpty);
    expect(ledger.stateOf(item), UploadState.refused);
    expect(ledger.refusalOf(item), 'owned_elsewhere');
    expect((await SyncLedger.open(ledgerFile())).refusalOf(item), 'owned_elsewhere');

    await store.withdraw(alice);
    expect(pending(), ['speakers/$alice']);
  });

  test('forgetting an item makes it pending again', () async {
    await collect();
    await acknowledgeAll();
    await ledger.forget('speakers/$alice');
    expect(pending(), ['speakers/$alice']);
  });

  test('pruning drops what the collection no longer holds', () async {
    await collect();
    await acknowledgeAll();
    await store.withdraw(alice);
    await ledger.prune(store);

    final kept = ledgerFile().readAsStringSync();
    expect(kept, isNot(contains(clip)));
    expect(kept, isNot(contains('consent-audio')));
    expect(kept, contains(bryn));
  });

  test('the ledger holds ids and digests, never text', () async {
    await collect();
    await acknowledgeAll();
    final kept = ledgerFile().readAsStringSync();
    expect(kept, isNot(contains('made-up words')));
    expect(kept, isNot(contains('bus stop')));
  });

  test('another server starts over', () async {
    await collect();
    await acknowledgeAll();
    await ledger.startOver(Uri.parse('https://other.example'));

    expect(pending(), hasLength(6));
    expect(pending(), isNot(contains('speakers/$cara')));
    expect((await SyncLedger.open(ledgerFile())).server, Uri.parse('https://other.example'));
  });

  test('a first restore number is kept and forgets nothing, also after reopening', () async {
    await collect();
    await acknowledgeAll();
    await ledger.observeRestoreNumber(firstNumber);

    expect(pending(), isEmpty);
    expect(ledger.restoreNumber, firstNumber);
    expect((await SyncLedger.open(ledgerFile())).restoreNumber, firstNumber);
  });

  test('the same restore number changes nothing', () async {
    await collect();
    await ledger.observeRestoreNumber(firstNumber);
    await acknowledgeAll();
    final before = ledger.revision.value;
    await ledger.observeRestoreNumber(firstNumber);

    expect(pending(), isEmpty);
    expect(ledger.revision.value, before);
  });

  test('another restore number forgets acknowledgements and refusals, keeping sent speakers and the server', () async {
    await collect();
    await ledger.observeRestoreNumber(firstNumber);
    final [withdrawal, refused, ...rest] = pendingUploads(store, ledger);
    await ledger.acknowledge(withdrawal);
    await ledger.refuse(refused, 'owned_elsewhere');
    for (final item in rest) {
      await ledger.acknowledge(item);
    }
    await ledger.observeRestoreNumber(restoredNumber);

    expect(pending(), hasLength(7));
    expect(pending().first, 'speakers/$cara');
    expect(ledger.refusalOf(refused), isNull);
    expect(ledger.restoreNumber, restoredNumber);
    final reopened = await SyncLedger.open(ledgerFile());
    expect(reopened.restoreNumber, restoredNumber);
    expect(reopened.server, server);
    expect(reopened.sentSpeakers, containsAll([alice, bryn, cara]));
    expect(pendingUploads(store, reopened), hasLength(7));
  });

  test('a ledger saved without a restore number opens with none', () async {
    await ledgerFile().writeAsString(
      '{"server":"https://rlp.example","sent_speakers":[],"acknowledged":{},"refused":{}}',
    );
    final opened = await SyncLedger.open(ledgerFile());

    expect(opened.restoreNumber, isNull);
    expect(opened.server, server);
  });

  test('another server forgets the restore number', () async {
    await ledger.observeRestoreNumber(firstNumber);
    await ledger.startOver(Uri.parse('https://other.example'));

    expect(ledger.restoreNumber, isNull);
    expect((await SyncLedger.open(ledgerFile())).restoreNumber, isNull);
  });

  test('a recording is uploaded once its row and audio are, and refused when either is', () async {
    await store.registerSpeaker(speaker(alice));
    await store.addRecording(recording(clip, alice), await wav('clip'));
    final clipped = store.recordings.single;
    final [_, row, audio] = pendingUploads(store, ledger);

    expect(ledger.recordingStatus(clipped, store.speaker(alice)), (state: UploadState.waiting, reason: null));
    await ledger.acknowledge(row);
    expect(ledger.recordingStatus(clipped, store.speaker(alice)), (state: UploadState.waiting, reason: null));
    await ledger.refuse(audio, 'invalid_audio');
    expect(ledger.recordingStatus(clipped, store.speaker(alice)), (
      state: UploadState.refused,
      reason: 'invalid_audio',
    ));
    await ledger.acknowledge(audio);
    expect(ledger.recordingStatus(clipped, store.speaker(alice)), (state: UploadState.uploaded, reason: null));
  });

  test('every change moves the revision on', () async {
    await store.registerSpeaker(speaker(alice));
    final item = pendingUploads(store, ledger).single;
    final before = ledger.revision.value;

    await ledger.acknowledge(item);
    await ledger.refuse(item, 'invalid');
    await ledger.forget(item.key);
    expect(ledger.revision.value, before + 3);
  });
}
