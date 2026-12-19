import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rlp_app/app.dart';
import 'package:rlp_app/app_services.dart';
import 'package:rlp_app/data/app_settings.dart';
import 'package:rlp_app/data/backend_link.dart';
import 'package:rlp_app/data/collection_store.dart';
import 'package:rlp_app/data/installed_packs.dart';
import 'package:rlp_app/data/speaker_picture_store.dart';
import 'package:rlp_app/data/sync_ledger.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/domain/upload_item.dart';
import 'package:rlp_app/services/model_store.dart';
import 'package:rlp_app/services/scratch_space.dart';

import '../test/support/fakes.dart';

/// Joins a running backend by its pasted join text, uploads two made-up
/// speakers' silent clips, then withdraws one. Pass the text the backend's
/// `enrol` command prints with `--dart-define=RLP_JOIN=<text>`.
///
/// Prints the speaker ids, so the server's snapshot can be checked after.
///
/// With `--dart-define=RLP_HANDSHAKE=<host directory>` it runs the end-to-end
/// acceptance instead, which waits on the person running the backend. It
/// leaves each file below in that directory and waits for the reply:
///
/// - `uploaded` holds `a=<id> b=<id> c=<id> d=<id>`: C allowed the phrasebook
///   only, so C and C's clip stay on the phone; D checked one of A's clips, and
///   the server holds the rest. Withdraw A
///   with `rlp-backend withdraw`, then leave `officer-withdrew`.
/// - `phone-withdrew`: the phone met the server's 410 for A and withdrew A,
///   then withdrew B itself. Leave `rejoin` holding the text of
///   `rlp-backend enrol --device <this device>`.
/// - `rejoined`: the phone left, rejoined with that text and uploaded a new
///   clip of D's.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const joinText = String.fromEnvironment('RLP_JOIN');

  testWidgets(
    'uploads two speakers\' recordings, then one speaker\'s withdrawal',
    (tester) async {
      final services = await startApp(tester);
      final store = services.store;
      await join(tester, services, joinText);

      final withdrawing = await registerSpeaker(tester);
      final staying = await registerSpeaker(tester);
      for (final speaker in [withdrawing, staying]) {
        await recordFreeSpeech(tester, speaker, 'made-up words one');
        await recordFreeSpeech(tester, speaker, 'made-up words two');
      }

      await openVolunteerTool(tester, 'Uploads');
      await waitFor(
        tester,
        () => find.text('4 uploaded').evaluate().isNotEmpty && pendingUploads(store, services.ledger).isEmpty,
      );
      expect(find.text('0 waiting'), findsOneWidget);
      expect(find.text('0 refused'), findsOneWidget);
      await home(tester);

      await withdrawOnPhone(tester, store, withdrawing);
      await waitFor(tester, () => pendingUploads(store, services.ledger).isEmpty && !services.uploader.sending.value);
      expect(store.recordings.map((recording) => recording.speaker).toSet(), {staying});

      // ignore: avoid_print
      print('rlp-sync withdrawn=$withdrawing kept=$staying');
    },
    skip: joinText.isEmpty || handshakeDir.isNotEmpty,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'meets a privacy officer\'s withdrawal, withdraws on the phone, and rejoins as the same device',
    (tester) async {
      final host = Directory(handshakeDir);
      final services = await startApp(tester);
      final store = services.store;
      await join(tester, services, joinText);

      final a = await registerSpeaker(tester);
      final b = await registerSpeaker(tester);
      final c = await registerSpeaker(tester, scope: 'Played to others in the phrasebook');
      final d = await registerSpeaker(tester);
      await recordFreeSpeech(tester, a, 'made-up words one');
      await recordFreeSpeech(tester, a, 'made-up words two');
      await recordFreeSpeech(tester, b, 'made-up words three');
      await recordFreeSpeech(tester, b, 'made-up words four');
      await recordFreeSpeech(tester, c, 'made-up words five');
      await recordFreeSpeech(tester, d, 'made-up words six');

      await open(tester, 'Check');
      await tapVisible(tester, find.text(d));
      expect(store.recordingsToValidate(d).first.speaker, a);
      await tapVisible(tester, find.text('Good'));
      await waitFor(tester, () => store.validations.any((validation) => validation.validator == d));
      await home(tester);
      await waitForUploads(tester, services);
      await openVolunteerTool(tester, 'Uploads');
      expect(find.text('5 uploaded'), findsOneWidget);
      expect(find.text('0 refused'), findsOneWidget);
      expect(find.text('1 stays on this phone'), findsOneWidget);
      expect(find.text('$c · Phrasebook only, so it stays on this phone.'), findsOneWidget);
      await home(tester);
      await tell(host, 'uploaded', 'a=$a b=$b c=$c d=$d');

      await awaitHost(tester, host, 'officer-withdrew');
      await recordFreeSpeech(tester, a, 'made-up words seven');
      await waitFor(tester, () => store.speaker(a)!.withdrawn);
      await waitForUploads(tester, services);
      expect(store.recordings.where((recording) => recording.speaker == a), isEmpty);
      expect(store.validations, isEmpty);

      await withdrawOnPhone(tester, store, b);
      await home(tester);
      await waitForUploads(tester, services);
      await tell(host, 'phone-withdrew', '');

      final rejoinText = await awaitHost(tester, host, 'rejoin');
      await openVolunteerTool(tester, 'Settings');
      await tapVisible(tester, find.widgetWithText(OutlinedButton, 'Leave'));
      await tester.tap(find.widgetWithText(FilledButton, 'Leave'));
      await waitFor(tester, () => services.link.status.value == LinkStatus.notJoined);
      await home(tester);
      await join(tester, services, rejoinText);
      await recordFreeSpeech(tester, d, 'made-up words eight');
      await waitForUploads(tester, services);
      await tell(host, 'rejoined', '');
    },
    skip: joinText.isEmpty || handshakeDir.isEmpty,
    timeout: const Timeout(Duration(minutes: 30)),
  );
}

/// The host directory the acceptance test and the person running the backend
/// exchange files through, which a simulator can read and write.
const handshakeDir = String.fromEnvironment('RLP_HANDSHAKE');

/// A small made-up pack with one language, one script and one phrase, carrying no files.
const _madeUpPack = '''
{
  "format": 1,
  "id": "made-up",
  "version": "1",
  "name": "Made-up",
  "files": [],
  "consent_explanation": {"version": "made-up-1", "placeholder": true, "english": "A made-up explanation."},
  "languages": [{"code": "qaa", "name": "Made-up language"}],
  "scripts": [{"code": "Latn", "name": "Latin"}],
  "asr_models": [],
  "topics": [{"id": "everyday", "english": "Everyday"}],
  "prompts": [{"id": "hello", "topic": "everyday", "english": "Hello", "text": {}}]
}
''';

/// Starts the app on an empty collection, not joined, with a silent recorder.
Future<AppServices> startApp(WidgetTester tester) async {
  final root = await Directory.systemTemp.createTemp('sync');
  addTearDown(() => root.delete(recursive: true));
  final pack = LanguagePack.parse(_madeUpPack);
  final store = await CollectionStore.open(Directory('${root.path}/collection'));
  final services = AppServices(
    packs: [pack],
    installed: InstalledPack(
      pack: pack,
      source: Uri.parse('https://packs.example/pack.json'),
      directory: Directory('${root.path}/pack'),
    ),
    installer: FakePackInstaller(),
    store: store,
    ledger: await SyncLedger.open(File('${store.root.path}/sync.json')),
    pictures: await SpeakerPictureStore.open(File('${store.root.path}/pictures.json'), speakers: const {}),
    models: ModelStore(Directory('${root.path}/models')),
    scratch: await ScratchSpace.open(Directory('${root.path}/temporary')),
    settingsFile: File('${root.path}/settings.json'),
    settings: const AppSettings(),
    link: await BackendLink.open(MemorySecretStore(), packId: pack.id),
    recorder: SilentRecorder(),
  );
  addTearDown(services.dispose);

  await tester.pumpWidget(RlpApp(services: services));
  await settle(tester);
  return services;
}

/// Joins by pasting [joinText] in Settings and confirming, then returns home.
Future<void> join(WidgetTester tester, AppServices services, String joinText) async {
  await openVolunteerTool(tester, 'Settings');
  await tapVisible(tester, find.text('Paste code'));
  await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), joinText);
  await tester.tap(find.text('Join'));
  await settle(tester);
  await tester.tap(find.text('Join'));
  await waitFor(tester, () => services.link.status.value == LinkStatus.joined);
  await home(tester);
}

/// Withdraws [speaker] from the Speakers list, leaving the list open.
Future<void> withdrawOnPhone(WidgetTester tester, CollectionStore store, String speaker) async {
  await openVolunteerTool(tester, 'Speakers');
  await tester.tap(find.descendant(of: find.widgetWithText(ListTile, speaker), matching: find.byTooltip('Withdraw')));
  await settle(tester);
  await tester.tap(find.widgetWithText(FilledButton, 'Withdraw'));
  await waitFor(tester, () => store.speaker(speaker)!.withdrawn);
}

/// Waits until the server holds everything on the phone, failing on any refusal.
Future<void> waitForUploads(WidgetTester tester, AppServices services) async {
  await services.uploader.upload();
  await waitFor(
    tester,
    () => pendingUploads(services.store, services.ledger).isEmpty && !services.uploader.sending.value,
  );
  final items = uploadItems(
    speakers: services.store.speakers,
    recordings: services.store.recordings,
    validations: services.store.validations,
    sentSpeakers: services.ledger.sentSpeakers,
  );
  expect([
    for (final item in items)
      if (services.ledger.stateOf(item) == UploadState.refused) item.key,
  ], isEmpty);
}

/// Leaves [contents] in [host] under [name] for the person running the backend.
Future<void> tell(Directory host, String name, String contents) async {
  final temporary = File('${host.path}/.$name');
  await temporary.writeAsString(contents, flush: true);
  await temporary.rename('${host.path}/$name');
  // ignore: avoid_print
  print('rlp-acceptance $name $contents');
}

/// Pumps until the person running the backend leaves a file named [name] in
/// [host], for up to 10 minutes, and returns its trimmed contents.
Future<String> awaitHost(WidgetTester tester, Directory host, String name) async {
  final file = File('${host.path}/$name');
  final clock = Stopwatch()..start();
  while (!file.existsSync()) {
    if (clock.elapsed > const Duration(minutes: 10)) fail('timed out waiting for $name');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await tester.pump();
  }
  return (await file.readAsString()).trim();
}

/// Registers a speaker who agreed to [scope], with a silent spoken
/// confirmation, and returns their number.
Future<String> registerSpeaker(
  WidgetTester tester, {
  String scope = 'Used to train speech and translation tools',
}) async {
  await openVolunteerTool(tester, 'Speakers');
  await tester.tap(find.text('New speaker'));
  await settle(tester);
  final id = tester.widget<SelectableText>(find.byType(SelectableText)).data!;

  await tapVisible(tester, find.text(scope));
  await recordClip(tester);
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Save'));
  await waitFor(tester, () => find.text('Keep this number').evaluate().isNotEmpty);
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Done'));
  await waitFor(tester, () => find.byType(SelectableText).evaluate().isEmpty);
  await home(tester);
  return id;
}

Future<void> recordFreeSpeech(WidgetTester tester, String speaker, String text) async {
  await open(tester, 'Record');
  await tapVisible(tester, find.text(speaker));
  await tapVisible(tester, find.text('Free speech'));
  await recordClip(tester);
  await tester.enterText(find.byType(TextField), text);
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Save'));
  await waitFor(tester, () => find.text('Free speech').evaluate().isNotEmpty);
  await home(tester);
}

Future<void> recordClip(WidgetTester tester) async {
  await tapVisible(tester, find.byTooltip('Record'));
  await waitFor(tester, () => find.byTooltip('Stop').evaluate().isNotEmpty);
  await tester.tap(find.byTooltip('Stop'));
  await waitFor(tester, () => find.byTooltip('Record again').evaluate().isNotEmpty);
}

Future<void> open(WidgetTester tester, String area) => tapVisible(tester, find.text(area));

Future<void> openVolunteerTool(WidgetTester tester, String tool) async {
  await open(tester, 'Volunteers and settings');
  await tapVisible(tester, find.text(tool));
}

/// Returns to the home screen, clearing any message that would cover its bottom row.
Future<void> home(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator).first).popUntil((route) => route.isFirst);
  tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();
  await settle(tester);
}

Future<void> tapVisible(WidgetTester tester, Finder target) async {
  // A long list builds only what is near the screen, so scroll to a target not yet built.
  if (target.evaluate().isEmpty) {
    await tester.dragUntilVisible(target, find.byType(Scrollable).first, const Offset(0, -200));
  }
  await tester.ensureVisible(target);
  await settle(tester);
  await tester.tap(target);
  await settle(tester);
}

/// Pumps frames for half a second of real time, as uploads keep progress indicators turning.
Future<void> settle(WidgetTester tester) async {
  for (var frame = 0; frame < 10; frame++) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await tester.pump();
  }
}

/// Pumps until [done] holds, failing after a minute.
Future<void> waitFor(WidgetTester tester, bool Function() done) async {
  final clock = Stopwatch()..start();
  while (!done()) {
    if (clock.elapsed > const Duration(minutes: 1)) fail('timed out waiting');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await tester.pump();
  }
}
