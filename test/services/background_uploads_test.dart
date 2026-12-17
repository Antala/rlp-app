import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/backend_link.dart';
import 'package:rlp_app/data/collection_store.dart';
import 'package:rlp_app/data/speaker_picture_store.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/join_code.dart';
import 'package:rlp_app/domain/speaker_picture.dart';
import 'package:rlp_app/services/background_uploads.dart';
import 'package:rlp_app/services/scratch_space.dart';

import '../support/fake_backend.dart';
import '../support/fakes.dart';
import '../support/wav_fixture.dart';
import 'uploader_test.dart' show alice, bryn, code, speaker;

/// [secrets], except that reading anything of [packId] fails as a missing Keychain does.
class LockedPackSecretStore implements SecretStore {
  LockedPackSecretStore(this._secrets, this.packId);

  final SecretStore _secrets;
  final String packId;

  @override
  Future<String?> read(String key) =>
      key.endsWith('.$packId') ? throw MissingPluginException('no Keychain') : _secrets.read(key);

  @override
  Future<void> write(String key, String value) => _secrets.write(key, value);

  @override
  Future<void> delete(String key) => _secrets.delete(key);
}

void main() {
  late Directory collections;
  late FakeBackend backend;
  late MemorySecretStore secrets;
  late ScratchSpace scratch;
  BackgroundUploads? uploads;

  setUp(() async {
    collections = await Directory.systemTemp.createTemp('collections');
    backend = await FakeBackend.start();
    backend.codes.add(code);
    secrets = MemorySecretStore();
    scratch = await ScratchSpace.open(await Directory.systemTemp.createTemp('scratch'));
    await (await BackendLink.open(secrets, packId: 'karenni')).join(JoinCode(server: backend.url, code: code));
    backend.requests.clear();
  });

  tearDown(() async {
    await uploads?.close();
    uploads = null;
    await backend.stop();
    await collections.delete(recursive: true);
    await scratch.temporary.delete(recursive: true);
  });

  Future<CollectionStore> collection(String packId) => CollectionStore.open(Directory('${collections.path}/$packId'));

  Future<void> until(bool Function() condition) async {
    for (var i = 0; i < 200 && !condition(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(condition(), isTrue);
  }

  test('a joined pack that is not open uploads its collection', () async {
    await (await collection('karenni')).registerSpeaker(speaker(alice));

    uploads = await BackgroundUploads.open(['karenni'], collections: collections, secrets: secrets, scratch: scratch);

    await until(() => backend.speakers.containsKey(alice));
  });

  test('a pack that has not joined uploads nothing', () async {
    await (await collection('karenni')).registerSpeaker(speaker(alice));
    await (await collection('other')).registerSpeaker(speaker(bryn));

    uploads = await BackgroundUploads.open(
      ['karenni', 'other'],
      collections: collections,
      secrets: secrets,
      scratch: scratch,
    );

    await until(() => backend.speakers.containsKey(alice));
    await uploads!.close();
    expect(backend.speakers.keys, [alice]);
  });

  test('a joined pack whose collection cannot be opened or read leaves the others uploading', () async {
    const brokenCode = 'BCDEFGHIJKLMNOPQRSTUVWXYZA';
    backend.codes.add(brokenCode);
    await (await BackendLink.open(secrets, packId: 'broken')).join(JoinCode(server: backend.url, code: brokenCode));
    await File('${collections.path}/broken').writeAsString('not a folder');
    const garbledCode = 'CDEFGHIJKLMNOPQRSTUVWXYZAB';
    backend.codes.add(garbledCode);
    await (await BackendLink.open(secrets, packId: 'garbled')).join(JoinCode(server: backend.url, code: garbledCode));
    await (await collection('garbled')).registerSpeaker(speaker(bryn));
    await File('${collections.path}/garbled/sync.json').writeAsString('{');
    const shapelessCode = 'DEFGHIJKLMNOPQRSTUVWXYZABC';
    backend.codes.add(shapelessCode);
    await (await BackendLink.open(
      secrets,
      packId: 'shapeless',
    )).join(JoinCode(server: backend.url, code: shapelessCode));
    await (await collection('shapeless')).registerSpeaker(speaker(bryn));
    await File('${collections.path}/shapeless/sync.json').writeAsString('{"server": 1}');
    const misshapenCode = 'EFGHIJKLMNOPQRSTUVWXYZABCD';
    backend.codes.add(misshapenCode);
    await (await BackendLink.open(
      secrets,
      packId: 'misshapen',
    )).join(JoinCode(server: backend.url, code: misshapenCode));
    await (await collection('misshapen')).registerSpeaker(speaker(bryn));
    await File('${collections.path}/misshapen/speakers.jsonl').writeAsString('[]\n');
    await (await collection('karenni')).registerSpeaker(speaker(alice));

    uploads = await BackgroundUploads.open(
      ['broken', 'garbled', 'shapeless', 'misshapen', 'karenni'],
      collections: collections,
      secrets: secrets,
      scratch: scratch,
    );

    await until(() => backend.speakers.containsKey(alice));
    expect(uploads!.unreadable, ['broken', 'garbled', 'shapeless', 'misshapen']);
  });

  test('a pack whose join cannot be read is left out, not counted as unreadable, and the others upload', () async {
    await (await collection('karenni')).registerSpeaker(speaker(alice));
    final locked = LockedPackSecretStore(secrets, 'locked');

    uploads = await BackgroundUploads.open(
      ['locked', 'karenni'],
      collections: collections,
      secrets: locked,
      scratch: scratch,
    );

    await until(() => backend.speakers.containsKey(alice));
    expect(uploads!.unreadable, isEmpty);
  });

  test('a joined pack whose upload ledger cannot be read keeps its files', () async {
    final unlisted = File('${collections.path}/karenni/audio/4f1c2b7e-0d3a-4c5e-9f6a-1b2c3d4e5f60.wav');
    await unlisted.create(recursive: true);
    await unlisted.writeAsBytes(silentWav());
    await File('${collections.path}/karenni/sync.json').writeAsString('{');

    uploads = await BackgroundUploads.open(['karenni'], collections: collections, secrets: secrets, scratch: scratch);

    expect(uploads!.unreadable, ['karenni']);
    expect(unlisted.existsSync(), isTrue);
  });

  test('a pack that has not joined is not counted as unreadable', () async {
    await File('${collections.path}/other').writeAsString('not a folder');

    uploads = await BackgroundUploads.open(['other'], collections: collections, secrets: secrets, scratch: scratch);

    expect(uploads!.unreadable, isEmpty);
  });

  test('a speaker withdrawn on the server is withdrawn in their pack, picture, exports and all', () async {
    final store = await collection('karenni');
    await store.registerSpeaker(speaker(alice));
    final pictures = await SpeakerPictureStore.open(File('${store.root.path}/pictures.json'), speakers: {alice});
    await pictures.chooseAll({alice: derivedChoice(alice)});
    final export = await scratch.exportFile('open', CalendarDate(2026, 12, 14)).writeAsString('made-up zip');
    backend.tombstones.add(alice);

    uploads = await BackgroundUploads.open(['karenni'], collections: collections, secrets: secrets, scratch: scratch);

    await until(() => backend.requests.where((request) => request.path == '/v1/speakers/$alice').length == 2);
    await uploads!.close();
    expect((await collection('karenni')).speaker(alice)!.withdrawn, isTrue);
    expect(
      (await SpeakerPictureStore.open(File('${store.root.path}/pictures.json'), speakers: {alice})).chosen,
      isEmpty,
    );
    expect(export.existsSync(), isFalse);
  });

  test('uploading soon tries again at once after a failure', () async {
    await (await collection('karenni')).registerSpeaker(speaker(alice));
    backend.reply(503);
    uploads = await BackgroundUploads.open(['karenni'], collections: collections, secrets: secrets, scratch: scratch);
    await until(() => backend.answers.isNotEmpty);
    // Let the failed pass set its wait, which uploading soon cuts short.
    await Future<void>.delayed(const Duration(milliseconds: 100));

    uploads!.uploadSoon();

    await until(() => backend.speakers.containsKey(alice));
  });
}
