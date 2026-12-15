import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/app_services.dart';
import 'package:rlp_app/data/app_settings.dart';
import 'package:rlp_app/data/backend_link.dart';
import 'package:rlp_app/data/collection_store.dart';
import 'package:rlp_app/data/sync_ledger.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/speaker.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/services/model_store.dart';
import 'package:rlp_app/services/scratch_space.dart';
import 'package:rlp_app/services/sync_client.dart';
import 'package:rlp_app/services/uploader.dart';

import 'support/fakes.dart';
import 'support/wav_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUp(() async => root = await Directory.systemTemp.createTemp('services'));

  tearDown(() => root.delete(recursive: true));

  Future<AppServices> open({BackendLink? link, Connect connect = SyncClient.new}) async {
    final pack = LanguagePack.parse(File('assets/languages/karenni.json').readAsStringSync());
    final store = await CollectionStore.open(Directory('${root.path}/collection'));
    return AppServices(
      packs: [pack],
      pack: pack,
      store: store,
      ledger: await SyncLedger.open(File('${store.root.path}/sync.json')),
      models: ModelStore(Directory('${root.path}/models')),
      scratch: await ScratchSpace.open(Directory('${root.path}/temporary')),
      settingsFile: File('${root.path}/settings.json'),
      settings: const AppSettings(),
      link: link ?? FakeBackendLink(),
      connect: connect,
    );
  }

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

  test('a Keychain that cannot be read leaves the phone not joined', () async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    const keychain = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    messenger.setMockMethodCallHandler(paths, (call) async => '${root.path}/${call.method}');
    messenger.setMockMethodCallHandler(keychain, (call) async => throw PlatformException(code: 'locked'));
    addTearDown(() {
      messenger.setMockMethodCallHandler(paths, null);
      messenger.setMockMethodCallHandler(keychain, null);
    });

    final services = await AppServices.load();
    addTearDown(services.dispose);

    expect(services.link.status.value, LinkStatus.notJoined);
    expect(services.link.credentials, isNull);
    expect(services.ledger.server, isNull);
  });
}
