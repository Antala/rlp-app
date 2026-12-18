import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/app.dart';
import 'package:rlp_app/app_services.dart';
import 'package:rlp_app/data/app_settings.dart';
import 'package:rlp_app/data/backend_link.dart';
import 'package:rlp_app/data/collection_store.dart';
import 'package:rlp_app/data/installed_packs.dart';
import 'package:rlp_app/data/speaker_picture_store.dart';
import 'package:rlp_app/data/sync_ledger.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/services/model_store.dart';
import 'package:rlp_app/services/pack_installer.dart';
import 'package:rlp_app/services/scratch_space.dart';
import 'package:rlp_app/services/sync_client.dart';
import 'package:rlp_app/ui/add_language_screen.dart';
import 'package:rlp_app/ui/home_screen.dart';

import 'support/fakes.dart';
import 'support/packs.dart';

/// A client whose server answers its device check at once, so that a pass with nothing to send touches no network.
class QuietClient extends SyncClient {
  QuietClient(super.credentials);

  @override
  Future<({SyncOutcome outcome, String? restoreNumber})> checkDevice() async =>
      (outcome: const Done(), restoreNumber: null);
}

void main() {
  late Directory root;
  late List<String> connected;
  late MemorySecretStore secrets;
  late List<LanguagePack> packs;
  late FakePackInstaller installer;
  final opened = <AppServices>[];

  setUp(() async {
    root = await Directory.systemTemp.createTemp('app');
    connected = [];
    secrets = MemorySecretStore();
    installer = FakePackInstaller();
    final json = jsonDecode(karenniJson()) as Map<String, dynamic>;
    packs = [
      LanguagePack.parse(jsonEncode(json)),
      LanguagePack.parse(jsonEncode({...json, 'id': 'second'})),
    ];
  });

  tearDown(() => root.delete(recursive: true));

  Directory collections() => Directory('${root.path}/collections');

  /// Keeps a join for [packId] whose token names the pack.
  void join(String packId) {
    secrets.values['backend_server.$packId'] = 'https://$packId.example';
    secrets.values['backend_token.$packId'] = 'rlpd_${packId.padRight(43, 'a')}';
  }

  /// The pack whose token each connection used.
  Set<String> packsConnected() => {for (final token in connected) token.substring(5).replaceAll(RegExp(r'a+$'), '')};

  Future<AppServices> openPack(
    String? packId, {
    File? settingsFile,
    SilentRecorder? recorder,
    AppSettings settings = const AppSettings(),
  }) async {
    final pack = packs.firstWhere(
      (pack) => pack.id == (packId ?? packs.first.id),
      orElse: () => throw ArgumentError.value(packId, 'packId', 'Not installed'),
    );
    final store = await CollectionStore.open(Directory('${collections().path}/${pack.id}'));
    final services = AppServices(
      packs: List.of(packs),
      installed: InstalledPack(pack: pack, source: karenniSource, directory: karenniDirectory),
      installer: installer,
      store: store,
      ledger: await SyncLedger.open(File('${store.root.path}/sync.json')),
      pictures: await SpeakerPictureStore.open(File('${store.root.path}/pictures.json'), speakers: const {}),
      models: ModelStore(Directory('${root.path}/models')),
      scratch: await ScratchSpace.open(Directory('${root.path}/temporary')),
      settingsFile: settingsFile ?? File('${root.path}/settings.json'),
      settings: settings,
      link: await BackendLink.open(secrets, packId: pack.id),
      recorder: recorder ?? SilentRecorder(),
      connect: (credentials) {
        connected.add(credentials.token);
        return QuietClient(credentials);
      },
    );
    opened.add(services);
    return services;
  }

  Future<AppServices> load({String? packId}) => openPack(packId);

  Future<void> settleUntil(WidgetTester tester, bool Function() done) async {
    for (var round = 0; round < 200 && !done(); round++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(done(), isTrue);
  }

  /// Unmounts the app and disposes every services it opened, pumping until they have finished.
  Future<void> closeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    var closed = false;
    unawaited(Future.wait([for (final services in opened) services.dispose()]).then((_) => closed = true));
    await settleUntil(tester, () => closed);
    opened.clear();
  }

  testWidgets('every joined pack uploads, open or not', (tester) async {
    join('karenni');
    join('second');
    final services = (await tester.runAsync(() => load(packId: 'karenni')))!;

    await tester.pumpWidget(RlpApp(services: services, secrets: secrets, load: load));

    await settleUntil(tester, () => packsConnected().containsAll({'karenni', 'second'}));
    await closeApp(tester);
  });

  testWidgets('checks every installed pack for an update once, after the first frame', (tester) async {
    final services = (await tester.runAsync(() => load(packId: 'karenni')))!;

    await tester.pumpWidget(RlpApp(services: services, secrets: secrets, load: load, metered: () async => false));
    await tester.pump();
    expect(installer.updateChecks, 1);

    var switched = false;
    unawaited(
      ServicesScope.switchPackOf(tester.element(find.byType(HomeScreen)))('second').then((_) => switched = true),
    );
    await settleUntil(tester, () => switched);
    expect(installer.updateChecks, 1);
    await closeApp(tester);
  });

  testWidgets('does not check for updates on a metered network', (tester) async {
    final services = (await tester.runAsync(() => load(packId: 'karenni')))!;

    await tester.pumpWidget(RlpApp(services: services, secrets: secrets, load: load, metered: () async => true));
    await tester.pump();

    expect(installer.updateChecks, 0);
    await closeApp(tester);
  });

  testWidgets('checks for updates on a metered network once the volunteer allows mobile data', (tester) async {
    final services = (await tester.runAsync(
      () => openPack('karenni', settings: const AppSettings(updateOnMobileData: true)),
    ))!;

    await tester.pumpWidget(RlpApp(services: services, secrets: secrets, load: load, metered: () async => true));
    await tester.pump();

    expect(installer.updateChecks, 1);
    await closeApp(tester);
  });

  testWidgets('a check for updates that fails leaves the app as it was', (tester) async {
    installer.updateError = const SocketException('offline');
    final services = (await tester.runAsync(() => load(packId: 'karenni')))!;

    await tester.pumpWidget(RlpApp(services: services, secrets: secrets, load: load, metered: () async => false));
    await tester.pump();

    expect(installer.updateChecks, 1);
    expect(find.byType(HomeScreen), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a start that updated a pack names it with its new version', (tester) async {
    final services = (await tester.runAsync(() => load(packId: 'karenni')))!;

    await tester.pumpWidget(
      RlpApp(
        services: services,
        secrets: secrets,
        load: load,
        updated: const [(name: 'Karenni', version: '2026-12-20')],
      ),
    );
    await tester.pump();

    expect(find.text('Karenni was updated to version 2026-12-20'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('switching packs uploads the one left behind', (tester) async {
    join('second');
    final services = (await tester.runAsync(() => load(packId: 'second')))!;
    await tester.pumpWidget(RlpApp(services: services, secrets: secrets, load: load));
    await settleUntil(tester, () => connected.isNotEmpty);
    connected.clear();

    final switchPack = ServicesScope.switchPackOf(tester.element(find.byType(HomeScreen)));
    var switched = false;
    unawaited(switchPack('karenni').then((_) => switched = true));
    await settleUntil(tester, () => switched);

    await settleUntil(tester, () => packsConnected().contains('second'));
    expect(packsConnected(), {'second'});
    await closeApp(tester);
  });

  testWidgets('a second switch waits for the first to finish', (tester) async {
    final services = (await tester.runAsync(() => load(packId: 'karenni')))!;
    final gate = Completer<void>();
    final started = <String?>[];
    Future<AppServices> heldLoad({String? packId}) async {
      started.add(packId);
      if (started.length == 1) await gate.future;
      return load(packId: packId);
    }

    await tester.pumpWidget(RlpApp(services: services, secrets: secrets, load: heldLoad));
    final switchPack = ServicesScope.switchPackOf(tester.element(find.byType(HomeScreen)));

    final first = switchPack('second');
    final second = switchPack('karenni');
    await settleUntil(tester, () => started.isNotEmpty);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    expect(started, ['second']);

    var done = false;
    unawaited(Future.wait([first, second]).then((_) => done = true));
    gate.complete();
    await settleUntil(tester, () => done);
    expect(started, ['second', 'karenni']);
    await closeApp(tester);
  });

  testWidgets('picking the open pack while a switch to it is under way opens it once', (tester) async {
    final services = (await tester.runAsync(() => load(packId: 'karenni')))!;
    final loads = <String?>[];
    Future<AppServices> countedLoad({String? packId}) {
      loads.add(packId);
      return load(packId: packId);
    }

    await tester.pumpWidget(RlpApp(services: services, secrets: secrets, load: countedLoad));
    final switchPack = ServicesScope.switchPackOf(tester.element(find.byType(HomeScreen)));

    var done = false;
    unawaited(Future.wait([switchPack('second'), switchPack('second')]).then((_) => done = true));
    await settleUntil(tester, () => done);

    expect(loads, ['second']);
    await closeApp(tester);
  });

  testWidgets('a pack that fails to load leaves the open pack in use and the others uploading', (tester) async {
    join('second');
    final services = (await tester.runAsync(() => load(packId: 'karenni')))!;
    Future<AppServices> failingLoad({String? packId}) async => throw const FileSystemException('unreadable');
    await tester.pumpWidget(RlpApp(services: services, secrets: secrets, load: failingLoad));
    await settleUntil(tester, () => connected.isNotEmpty);
    connected.clear();
    final context = tester.element(find.byType(HomeScreen));

    Object? failure;
    unawaited(ServicesScope.switchPackOf(context)('second').catchError((Object error) => failure = error));
    await settleUntil(tester, () => failure != null);

    await settleUntil(tester, () => packsConnected().contains('second'));
    expect(ServicesScope.of(tester.element(find.byType(HomeScreen))).pack.id, 'karenni');
    await closeApp(tester);
  });

  testWidgets('a pack that cannot be remembered is closed, and the others upload again', (tester) async {
    join('karenni');
    final services = (await tester.runAsync(() => load(packId: 'second')))!;
    final unwritable = <AppServices>[];
    Future<AppServices> unrememberedLoad({String? packId}) async {
      final next = await openPack(packId, settingsFile: File(root.path));
      unwritable.add(next);
      return next;
    }

    await tester.pumpWidget(RlpApp(services: services, secrets: secrets, load: unrememberedLoad));
    await settleUntil(tester, () => connected.isNotEmpty);
    connected.clear();

    Object? failure;
    unawaited(
      ServicesScope.switchPackOf(tester.element(find.byType(HomeScreen)))('karenni')
          .catchError((Object error) => failure = error),
    );
    await settleUntil(tester, () => failure != null);

    await settleUntil(tester, () => packsConnected().contains('karenni'));
    expect(ServicesScope.of(tester.element(find.byType(HomeScreen))).pack.id, 'second');
    expect((unwritable.single.recorder as SilentRecorder).disposed, isTrue);
    await closeApp(tester);
  });

  testWidgets('a switch that fails once the app is gone leaves nothing uploading', (tester) async {
    join('second');
    final services = (await tester.runAsync(() => load(packId: 'karenni')))!;
    final gate = Completer<void>();
    Future<AppServices> heldFailingLoad({String? packId}) async {
      await gate.future;
      throw const FileSystemException('unreadable');
    }

    await tester.pumpWidget(RlpApp(services: services, secrets: secrets, load: heldFailingLoad));
    await settleUntil(tester, () => connected.isNotEmpty);
    Object? failure;
    unawaited(
      ServicesScope.switchPackOf(tester.element(find.byType(HomeScreen)))('second')
          .catchError((Object error) => failure = error),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));

    await closeApp(tester);
    connected.clear();
    gate.complete();
    await settleUntil(tester, () => failure != null);
    for (var round = 0; round < 25; round++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }

    expect(connected, isEmpty);
  });

  testWidgets('a pack that fails to close is still switched away from, and uploads in the background', (tester) async {
    join('karenni');
    final services = (await tester.runAsync(() => openPack('karenni', recorder: StuckRecorder())))!;
    opened.remove(services);
    await tester.pumpWidget(RlpApp(services: services, secrets: secrets, load: load));
    await settleUntil(tester, () => connected.isNotEmpty);
    connected.clear();

    var switched = false;
    unawaited(
      ServicesScope.switchPackOf(tester.element(find.byType(HomeScreen)))('second').then((_) => switched = true),
    );
    await settleUntil(tester, () => switched);
    await tester.pump();

    expect(ServicesScope.of(tester.element(find.byType(HomeScreen))).pack.id, 'second');
    await settleUntil(tester, () => packsConnected().contains('karenni'));
    await closeApp(tester);
  });

  testWidgets('a switch to a pack that is not installed is refused, and the open pack stays', (tester) async {
    final services = (await tester.runAsync(() => load(packId: 'karenni')))!;
    await tester.pumpWidget(RlpApp(services: services, secrets: secrets, load: load));

    Object? failure;
    unawaited(
      ServicesScope.switchPackOf(tester.element(find.byType(HomeScreen)))('nowhere')
          .catchError((Object error) => failure = error),
    );
    await settleUntil(tester, () => failure != null);

    expect(failure, isA<ArgumentError>());
    expect(ServicesScope.of(tester.element(find.byType(HomeScreen))).pack.id, 'karenni');
    await closeApp(tester);
  });

  testWidgets('a pack installed while the app runs can be switched to', (tester) async {
    final services = (await tester.runAsync(() => load(packId: 'karenni')))!;
    await tester.pumpWidget(RlpApp(services: services, secrets: secrets, load: load));
    packs.add(LanguagePack.parse(karenniJson().replaceFirst('"karenni"', '"third"')));

    var switched = false;
    unawaited(
      ServicesScope.switchPackOf(tester.element(find.byType(HomeScreen)))('third').then((_) => switched = true),
    );
    await settleUntil(tester, () => switched);
    await tester.pump();

    final open = ServicesScope.of(tester.element(find.byType(HomeScreen)));
    expect(open.pack.id, 'third');
    expect(open.packs.map((pack) => pack.id), ['karenni', 'second', 'third']);
    await closeApp(tester);
  });

  testWidgets('with no language installed the app opens to Add a language, then home once one is added', (
    tester,
  ) async {
    final installer = FakePackInstaller();
    await tester.pumpWidget(AddLanguageApp(installer: installer, secrets: secrets, load: load));
    expect(find.byType(AddLanguageScreen), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'https://packs.example/karenni/pack.json');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await settleUntil(tester, () => find.byType(HomeScreen).evaluate().isNotEmpty);

    expect(ServicesScope.of(tester.element(find.byType(HomeScreen))).pack.id, 'karenni');
    expect(File('${root.path}/settings.json').readAsStringSync(), contains('karenni'));
    await closeApp(tester);
  });

  testWidgets('a join code on Add a language joins the installed pack under its own id', (tester) async {
    final installer = FakePackInstaller();
    await tester.pumpWidget(AddLanguageApp(installer: installer, secrets: secrets, load: load));

    await tester.enterText(
      find.byType(TextField),
      '{"rlp":1,"url":"https://rlp.example","code":"ABCDEFGHIJKLMNOPQRSTUVWXYZ"}',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(installer.requested, [Uri.parse('https://rlp.example/v1/pack/pack.json')]);
    expect(find.text('Join rlp.example?'), findsOneWidget);
    await closeApp(tester);
  });

  group('with no language open, a copy that no longer opens', () {
    Future<FakePackInstaller> paste(WidgetTester tester, String text) async {
      final installer = FakePackInstaller()..error = PackInstalledElsewhereException(karenniPack());
      await tester.pumpWidget(AddLanguageApp(installer: installer, secrets: secrets, load: load));
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      return installer;
    }

    testWidgets('is replaced from the server its language has joined, and opened', (tester) async {
      join('karenni');
      final installer = await paste(tester, 'https://karenni.example/v1/pack/pack.json');
      await tester.tap(find.widgetWithText(FilledButton, 'Replace'));
      await settleUntil(tester, () => find.byType(HomeScreen).evaluate().isNotEmpty);

      expect(installer.replaced, [Uri.parse('https://karenni.example/v1/pack/pack.json')]);
      expect(ServicesScope.of(tester.element(find.byType(HomeScreen))).pack.id, 'karenni');
      await closeApp(tester);
    });

    testWidgets('is not offered to be replaced from a server that revoked this phone', (tester) async {
      secrets.values['backend_server.karenni'] = 'https://karenni.example';
      final installer = await paste(tester, 'https://karenni.example/v1/pack/pack.json');
      expect(find.text('Replace Karenni?'), findsNothing);
      expect(installer.replaced, isEmpty);
      await closeApp(tester);
    });

    testWidgets('is not offered to be replaced when its language has joined none', (tester) async {
      final installer = await paste(tester, 'https://karenni.example/v1/pack/pack.json');
      expect(find.text('Replace Karenni?'), findsNothing);
      expect(installer.replaced, isEmpty);
      await closeApp(tester);
    });
  });

  testWidgets('a joined pack whose recordings cannot be read is named to the screens', (tester) async {
    join('second');
    await tester.runAsync(() async {
      final speakers = File('${collections().path}/second/speakers.jsonl');
      await speakers.create(recursive: true);
      await speakers.writeAsString('[]\n');
    });
    final services = (await tester.runAsync(() => load(packId: 'karenni')))!;

    await tester.pumpWidget(RlpApp(services: services, secrets: secrets, load: load));
    final unreadable = ServicesScope.unreadablePacksOf(tester.element(find.byType(HomeScreen)));

    await settleUntil(tester, () => unreadable.value.isNotEmpty);
    expect(unreadable.value, ['second']);
    await closeApp(tester);
  });
}
