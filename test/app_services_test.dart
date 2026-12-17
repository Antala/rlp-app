import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/app_services.dart';
import 'package:rlp_app/data/app_settings.dart';
import 'package:rlp_app/data/backend_link.dart';
import 'package:rlp_app/data/collection_store.dart';
import 'package:rlp_app/data/speaker_picture_store.dart';
import 'package:rlp_app/data/sync_ledger.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/speaker.dart';
import 'package:rlp_app/domain/speaker_picture.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/services/clip_player.dart';
import 'package:rlp_app/services/clip_recorder.dart';
import 'package:rlp_app/services/model_store.dart';
import 'package:rlp_app/services/scratch_space.dart';
import 'package:rlp_app/services/sync_client.dart';
import 'package:rlp_app/services/uploader.dart';

import 'support/colliding_ids.dart';
import 'support/fakes.dart';
import 'support/wav_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUp(() async => root = await Directory.systemTemp.createTemp('services'));

  tearDown(() => root.delete(recursive: true));

  Future<AppServices> open({
    BackendLink? link,
    Connect connect = SyncClient.new,
    ClipRecorder? recorder,
    ClipPlayer? player,
  }) async {
    final pack = LanguagePack.parse(File('assets/languages/karenni.json').readAsStringSync());
    final store = await CollectionStore.open(Directory('${root.path}/collection'));
    return AppServices(
      packs: [pack],
      pack: pack,
      store: store,
      ledger: await SyncLedger.open(File('${store.root.path}/sync.json')),
      pictures: await SpeakerPictureStore.open(
        File('${store.root.path}/pictures.json'),
        speakers: {for (final speaker in store.speakers) speaker.id},
      ),
      models: ModelStore(Directory('${root.path}/models')),
      scratch: await ScratchSpace.open(Directory('${root.path}/temporary')),
      settingsFile: File('${root.path}/settings.json'),
      settings: const AppSettings(),
      link: link ?? FakeBackendLink(),
      connect: connect,
      recorder: recorder,
      player: player,
    );
  }

  test('closing releases the player even when the recorder fails to close', () async {
    final player = ReleasedPlayer();
    final services = await open(recorder: StuckRecorder(), player: player);

    await expectLater(services.dispose(), throwsA(isA<FileSystemException>()));

    expect(player.released, isTrue);
  });

  test('disposing creates no recorder or player that was never used', () async {
    final services = await open();
    await services.dispose();
  });

  test('withdrawing forgets what the server held of the speaker', () async {
    final services = await open();
    const clip = '4f1c2b7e-0d3a-4c5e-9f6a-1b2c3d4e5f60';
    final today = CalendarDate(2026, 12, 14);
    await services.store.registerSpeaker(
      Speaker(
        id: 'spk-0a1b2c',
        variety: 'kyu',
        scopes: {ConsentScope.training},
        hasConsentAudio: false,
        consentedOn: today,
      ),
    );
    await services.store.addRecording(
      Recording(
        id: clip,
        language: 'kyu',
        script: 'Kali',
        text: 'made-up words',
        textStatus: TextStatus.transcribed,
        english: null,
        mode: RecordingMode.free,
        promptId: null,
        speaker: 'spk-0a1b2c',
        durationSeconds: 1,
        recordedOn: today,
        appVersion: '1.0.0',
      ),
      File('${root.path}/clip.wav')..writeAsBytesSync(silentWav()),
    );
    for (final item in pendingUploads(services.store, services.ledger)) {
      await services.ledger.acknowledge(item);
    }

    await services.withdraw('spk-0a1b2c');
    expect(File('${services.store.root.path}/sync.json').readAsStringSync(), isNot(contains(clip)));
  });

  Speaker madeUp(String id) => Speaker(
    id: id,
    variety: 'kyu',
    scopes: {ConsentScope.training},
    hasConsentAudio: false,
    consentedOn: CalendarDate(2026, 12, 14),
  );

  test('withdrawing deletes the speaker\'s picture', () async {
    final services = await open();
    await services.store.registerSpeaker(madeUp('spk-0a1b2c'));
    await services.store.registerSpeaker(madeUp('spk-3d4e5f'));
    const fish = (picture: SpeakerPicture.fish, colour: SpeakerColour.red);
    await services.pictures.choose('spk-0a1b2c', (picture: SpeakerPicture.bird, colour: SpeakerColour.red));
    await services.pictures.choose('spk-3d4e5f', fish);

    await services.withdraw('spk-0a1b2c');

    expect(services.pictures.chosen, {'spk-3d4e5f': fish});
    expect(File('${services.store.root.path}/pictures.json').readAsStringSync(), isNot(contains('spk-0a1b2c')));
  });

  test('a withdrawn speaker has no picture, and every current one has their own', () async {
    final services = await open();
    for (final id in ['spk-0a1b2c', 'spk-3d4e5f', 'spk-6a7b8c']) {
      await services.store.registerSpeaker(madeUp(id));
    }
    await services.store.withdraw('spk-3d4e5f');

    final pictures = services.speakerPictures;
    expect(pictures.keys, unorderedEquals(['spk-0a1b2c', 'spk-6a7b8c']));
    expect(pictures['spk-0a1b2c'], isNot(pictures['spk-6a7b8c']));
  });

  test('a joined phone uploads once started, and stops on disposal', () async {
    final connected = <DeviceCredentials>[];
    final link = FakeBackendLink()
      ..server = Uri.parse('https://rlp.example')
      ..status.value = LinkStatus.joined;
    final services = await open(
      link: link,
      connect: (credentials) {
        connected.add(credentials);
        return SyncClient(credentials);
      },
    );

    services.uploader.start();
    await services.uploader.upload();
    expect(connected, hasLength(1));

    await services.dispose();
    await services.uploader.upload();
    expect(connected, hasLength(1));
  });

  /// Puts the app's directories under [root], for [AppServices.load], with a Keychain that answers [keychain] and tells [keychainKeys] each key asked for.
  void fakePlatform({Future<Object?> Function()? keychain, void Function(String key)? keychainKeys}) {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    const secrets = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    messenger.setMockMethodCallHandler(paths, (call) async => '${root.path}/${call.method}');
    messenger.setMockMethodCallHandler(secrets, (call) async {
      final key = (call.arguments as Map?)?['key'];
      if (key is String) keychainKeys?.call(key);
      return keychain?.call();
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(paths, null);
      messenger.setMockMethodCallHandler(secrets, null);
    });
  }

  Directory loadedCollection() => Directory('${root.path}/getApplicationDocumentsDirectory/collections/karenni');

  test('a pack whose collection cannot be read is named, with every pack, and its files are left alone', () async {
    fakePlatform();
    final speakers = File('${loadedCollection().path}/speakers.jsonl');
    await speakers.create(recursive: true);
    await speakers.writeAsString('[]\n');
    final audio = File('${loadedCollection().path}/audio/4f1c2b7e-0d3a-4c5e-9f6a-1b2c3d4e5f60.wav');
    await audio.create(recursive: true);
    await audio.writeAsBytes(silentWav());

    final failure = await AppServices.load().then<Object?>((_) => null, onError: (Object error) => error);

    expect(failure, isA<UnreadablePackException>());
    final unreadable = failure! as UnreadablePackException;
    expect(unreadable.pack.id, 'karenni');
    expect([for (final pack in unreadable.packs) pack.id], ['karenni']);
    expect(await speakers.readAsString(), '[]\n');
    expect(audio.existsSync(), isTrue);
  });

  test('a pack whose upload ledger cannot be read is named, and its files are left alone', () async {
    fakePlatform();
    final ledger = File('${loadedCollection().path}/sync.json');
    await ledger.create(recursive: true);
    await ledger.writeAsString('{');
    final unlisted = File('${loadedCollection().path}/audio/4f1c2b7e-0d3a-4c5e-9f6a-1b2c3d4e5f60.wav');
    await unlisted.create(recursive: true);
    await unlisted.writeAsBytes(silentWav());

    await expectLater(AppServices.load(), throwsA(isA<UnreadablePackException>()));

    expect(unlisted.existsSync(), isTrue);
  });

  test('a pack that cannot be read still has the last run\'s clips cleared away', () async {
    fakePlatform();
    final speakers = File('${loadedCollection().path}/speakers.jsonl');
    await speakers.create(recursive: true);
    await speakers.writeAsString('[]\n');
    final clip = File('${root.path}/getTemporaryDirectory/clips/left-behind.wav');
    await clip.create(recursive: true);
    await clip.writeAsBytes(silentWav());

    await expectLater(AppServices.load(), throwsA(isA<UnreadablePackException>()));

    expect(clip.existsSync(), isFalse);
  });

  test('a pack opened in place of an unreadable one is opened again at the next start', () async {
    fakePlatform();
    await Directory('${root.path}/getApplicationSupportDirectory').create();

    final services = await AppServices.loadInstead('karenni');
    addTearDown(services.dispose);

    final settings = File('${root.path}/getApplicationSupportDirectory/settings.json');
    expect(await settings.readAsString(), contains('karenni'));
  });

  test('an unreadable pack does not repeat what its files hold', () {
    const cause = FormatException('Unexpected character', '{"id":"spk-0a1b2c"');
    final pack = LanguagePack.parse(File('assets/languages/karenni.json').readAsStringSync());

    final unreadable = UnreadablePackException(pack: pack, packs: [pack], cause: cause);

    expect('$unreadable', isNot(contains('spk-0a1b2c')));
  });

  test('a Keychain that cannot be read leaves the phone not joined', () async {
    fakePlatform(keychain: () async => throw PlatformException(code: 'locked'));

    final services = await AppServices.load();
    addTearDown(services.dispose);

    expect(services.link.status.value, LinkStatus.notJoined);
    expect(services.link.credentials, isNull);
    expect(services.ledger.server, isNull);
  });

  test('the join is kept under the language pack that is open', () async {
    final keys = <String>{};
    fakePlatform(keychain: () async => null, keychainKeys: keys.add);

    final services = await AppServices.load();
    addTearDown(services.dispose);

    expect(keys, containsAll(['backend_server.karenni', 'backend_token.karenni']));
  });

  test('starting deletes the pictures of speakers who are not current, as after an interrupted withdrawal', () async {
    fakePlatform();
    final collection = loadedCollection();
    final store = await CollectionStore.open(collection);
    await store.registerSpeaker(madeUp('spk-0a1b2c'));
    await store.registerSpeaker(madeUp('spk-3d4e5f'));
    await store.withdraw('spk-3d4e5f');
    final pictures = await SpeakerPictureStore.open(
      File('${collection.path}/pictures.json'),
      speakers: {'spk-0a1b2c', 'spk-3d4e5f', 'spk-6a7b8c'},
    );
    for (final id in ['spk-0a1b2c', 'spk-3d4e5f', 'spk-6a7b8c']) {
      await pictures.choose(id, derivedChoice(id));
    }

    final services = await AppServices.load();
    addTearDown(services.dispose);

    expect(services.pictures.chosen.keys, ['spk-0a1b2c']);
  });

  test('starting keeps the picture shown to every current speaker who has not chosen one, in one write', () async {
    fakePlatform();
    final store = await CollectionStore.open(loadedCollection());
    for (final id in ['spk-0a1b2c', 'spk-3d4e5f', 'spk-6a7b8c', 'spk-9c8d7e']) {
      await store.registerSpeaker(madeUp(id));
    }
    await store.withdraw('spk-6a7b8c');
    const chosen = (picture: SpeakerPicture.fish, colour: SpeakerColour.red);
    final pictures = await SpeakerPictureStore.open(
      File('${loadedCollection().path}/pictures.json'),
      speakers: {'spk-9c8d7e'},
    );
    await pictures.choose('spk-9c8d7e', chosen);

    final services = await AppServices.load();
    addTearDown(services.dispose);

    expect(services.pictures.chosen, services.speakerPictures);
    expect(services.pictures.chosen.keys, unorderedEquals(['spk-0a1b2c', 'spk-3d4e5f', 'spk-9c8d7e']));
    expect(services.pictures.chosen['spk-9c8d7e'], chosen);
    expect(services.pictures.revision.value, 1);
    final reopened = await SpeakerPictureStore.open(
      File('${loadedCollection().path}/pictures.json'),
      speakers: {'spk-0a1b2c', 'spk-3d4e5f', 'spk-9c8d7e'},
    );
    expect(reopened.chosen, services.speakerPictures);
  });

  test('a speaker whose derived picture another held keeps the one shown when that speaker withdraws', () async {
    fakePlatform();
    final (earlier, later) = collidingIds();
    final store = await CollectionStore.open(loadedCollection());
    await store.registerSpeaker(madeUp(earlier));
    await store.registerSpeaker(madeUp(later));

    final services = await AppServices.load();
    addTearDown(services.dispose);
    final shown = services.speakerPictures[later];
    expect(shown, isNot(derivedChoice(later)));

    await services.withdraw(earlier);

    expect(services.speakerPictures[later], shown);
  });

  test('registering succeeds when the picture cannot be written', () async {
    final services = await open();
    Directory('${services.store.root.path}/pictures.json').createSync();

    await services.registerSpeaker(madeUp('spk-0a1b2c'));

    expect(services.store.speaker('spk-0a1b2c'), isNotNull);
  });

  test('starting opens when the pictures cannot be written', () async {
    fakePlatform();
    final store = await CollectionStore.open(loadedCollection());
    await store.registerSpeaker(madeUp('spk-0a1b2c'));
    Directory('${loadedCollection().path}/pictures.json').createSync();

    final services = await AppServices.load();
    addTearDown(services.dispose);

    expect(services.speakerPictures.keys, ['spk-0a1b2c']);
  });
}
