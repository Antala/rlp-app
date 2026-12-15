import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rlp_app/app.dart';
import 'package:rlp_app/app_services.dart';
import 'package:rlp_app/data/app_settings.dart';
import 'package:rlp_app/data/backend_link.dart';
import 'package:rlp_app/data/collection_store.dart';
import 'package:rlp_app/data/sync_ledger.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/services/model_store.dart';
import 'package:rlp_app/services/scratch_space.dart';

import '../test/support/fakes.dart';

/// Joins a running backend by its pasted join text, uploads two made-up
/// speakers' silent clips, then withdraws one. Pass the text the backend's
/// `enrol` command prints with `--dart-define=RLP_JOIN=<text>`.
///
/// Prints the speaker ids, so the server's snapshot can be checked after.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const joinText = String.fromEnvironment('RLP_JOIN');

  testWidgets(
    'uploads two speakers\' recordings, then one speaker\'s withdrawal',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('sync');
      addTearDown(() => root.delete(recursive: true));
      final pack = LanguagePack.parse(await rootBundle.loadString('assets/languages/karenni.json'));
      final store = await CollectionStore.open(Directory('${root.path}/collection'));
      final services = AppServices(
        packs: [pack],
        pack: pack,
        store: store,
        ledger: await SyncLedger.open(File('${store.root.path}/sync.json')),
        models: ModelStore(Directory('${root.path}/models')),
        scratch: await ScratchSpace.open(Directory('${root.path}/temporary')),
        settingsFile: File('${root.path}/settings.json'),
        settings: const AppSettings(),
        link: await BackendLink.open(MemorySecretStore()),
        recorder: SilentRecorder(),
      );
      addTearDown(services.dispose);

      await tester.pumpWidget(RlpApp(services: services));
      await settle(tester);

      await open(tester, 'Settings');
      await tapVisible(tester, find.text('Paste code'));
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), joinText);
      await tester.tap(find.text('Join'));
      await waitFor(tester, () => services.link.status.value == LinkStatus.joined);
      await home(tester);

      final withdrawing = await registerSpeaker(tester, spokenConsent: true);
      final staying = await registerSpeaker(tester, spokenConsent: false);
      for (final speaker in [withdrawing, staying]) {
        await recordFreeSpeech(tester, speaker, 'made-up words one');
        await recordFreeSpeech(tester, speaker, 'made-up words two');
      }

      await open(tester, 'Uploads');
      await waitFor(
        tester,
        () => find.text('4 uploaded').evaluate().isNotEmpty && pendingUploads(store, services.ledger).isEmpty,
      );
      expect(find.text('0 waiting'), findsOneWidget);
      expect(find.text('0 refused'), findsOneWidget);
      await home(tester);

      await open(tester, 'Speakers');
      await tester.tap(
        find.descendant(of: find.widgetWithText(ListTile, withdrawing), matching: find.byTooltip('Withdraw')),
      );
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Withdraw'));
      await waitFor(tester, () => store.speaker(withdrawing)!.withdrawn);
      await waitFor(tester, () => pendingUploads(store, services.ledger).isEmpty && !services.uploader.sending.value);
      expect(store.recordings.map((recording) => recording.speaker).toSet(), {staying});

      // ignore: avoid_print
      print('rlp-sync withdrawn=$withdrawing kept=$staying');
    },
    skip: joinText.isEmpty,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

/// Registers a speaker who agreed to training, with silent spoken consent when
/// [spokenConsent], and returns their number.
Future<String> registerSpeaker(WidgetTester tester, {required bool spokenConsent}) async {
  await open(tester, 'Speakers');
  await tester.tap(find.text('New speaker'));
  await settle(tester);
  final id = tester.widget<SelectableText>(find.byType(SelectableText)).data!;

  await tapVisible(tester, find.text('Used to train speech and translation tools'));
  if (spokenConsent) await recordClip(tester);
  await tapVisible(tester, find.text('The paper form is signed and shows this number'));
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Save'));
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
