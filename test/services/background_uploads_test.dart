import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/backend_link.dart';
import 'package:rlp_app/data/collection_store.dart';
import 'package:rlp_app/data/speaker_picture_store.dart';
import 'package:rlp_app/domain/join_code.dart';
import 'package:rlp_app/domain/speaker_picture.dart';
import 'package:rlp_app/services/background_uploads.dart';

import '../support/fake_backend.dart';
import '../support/fakes.dart';
import 'uploader_test.dart' show alice, bryn, code, speaker;

void main() {
  late Directory collections;
  late FakeBackend backend;
  late MemorySecretStore secrets;
  BackgroundUploads? uploads;

  setUp(() async {
    collections = await Directory.systemTemp.createTemp('collections');
    backend = await FakeBackend.start();
    backend.codes.add(code);
    secrets = MemorySecretStore();
    await (await BackendLink.open(secrets, packId: 'karenni')).join(JoinCode(server: backend.url, code: code));
    backend.requests.clear();
  });

  tearDown(() async {
    await uploads?.close();
    uploads = null;
    await backend.stop();
    await collections.delete(recursive: true);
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

    uploads = await BackgroundUploads.open(['karenni'], collections: collections, secrets: secrets);

    await until(() => backend.speakers.containsKey(alice));
  });

  test('a pack that has not joined uploads nothing', () async {
    await (await collection('karenni')).registerSpeaker(speaker(alice));
    await (await collection('other')).registerSpeaker(speaker(bryn));

    uploads = await BackgroundUploads.open(['karenni', 'other'], collections: collections, secrets: secrets);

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
    await (await collection('karenni')).registerSpeaker(speaker(alice));

    uploads = await BackgroundUploads.open(
      ['broken', 'garbled', 'karenni'],
      collections: collections,
      secrets: secrets,
    );

    await until(() => backend.speakers.containsKey(alice));
  });

  test('a speaker withdrawn on the server is withdrawn in their pack, picture and all', () async {
    final store = await collection('karenni');
    await store.registerSpeaker(speaker(alice));
    final pictures = await SpeakerPictureStore.open(File('${store.root.path}/pictures.json'), speakers: {alice});
    await pictures.chooseAll({alice: derivedChoice(alice)});
    backend.tombstones.add(alice);

    uploads = await BackgroundUploads.open(['karenni'], collections: collections, secrets: secrets);

    await until(() => backend.requests.where((request) => request.path == '/v1/speakers/$alice').length == 2);
    await uploads!.close();
    expect((await collection('karenni')).speaker(alice)!.withdrawn, isTrue);
    expect(
      (await SpeakerPictureStore.open(File('${store.root.path}/pictures.json'), speakers: {alice})).chosen,
      isEmpty,
    );
  });

  test('uploading soon tries again at once after a failure', () async {
    await (await collection('karenni')).registerSpeaker(speaker(alice));
    backend.reply(503);
    uploads = await BackgroundUploads.open(['karenni'], collections: collections, secrets: secrets);
    await until(() => backend.answers.isNotEmpty);
    // Let the failed pass set its wait, which uploading soon cuts short.
    await Future<void>.delayed(const Duration(milliseconds: 100));

    uploads!.uploadSoon();

    await until(() => backend.speakers.containsKey(alice));
  });
}
