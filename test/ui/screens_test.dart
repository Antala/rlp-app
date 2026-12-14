import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/app.dart';
import 'package:rlp_app/app_services.dart';
import 'package:rlp_app/data/app_settings.dart';
import 'package:rlp_app/data/collection_store.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/speaker.dart';
import 'package:rlp_app/l10n/app_localizations.dart';
import 'package:rlp_app/services/clip_recorder.dart';
import 'package:rlp_app/services/model_store.dart';
import 'package:rlp_app/ui/export_screen.dart';
import 'package:rlp_app/ui/home_screen.dart';
import 'package:rlp_app/ui/phrasebook_screen.dart';
import 'package:rlp_app/ui/record_screens.dart';
import 'package:rlp_app/ui/register_speaker_screen.dart';
import 'package:rlp_app/ui/settings_screen.dart';
import 'package:rlp_app/ui/speakers_screen.dart';
import 'package:rlp_app/ui/common.dart';
import 'package:rlp_app/ui/validate_screen.dart';

import '../support/wav_fixture.dart';

/// Writes a second of silence instead of using the microphone.
class SilentRecorder implements ClipRecorder {
  String? _path;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> start(String path) async => _path = path;

  @override
  Future<String?> stop() async {
    File(_path!).writeAsBytesSync(silentWav(seconds: 1.5));
    return _path;
  }

  @override
  Future<void> dispose() async {}
}

Speaker speaker(String id, {Set<ConsentScope> scopes = const {ConsentScope.phrasebook, ConsentScope.training}}) =>
    Speaker(id: id, variety: 'kyu', scopes: scopes, hasConsentAudio: false, consentedOn: CalendarDate(2026, 12, 14));

Recording recording(String id, String speakerId, {String text = ''}) => Recording(
  id: id,
  language: 'kyu',
  script: 'Kali',
  text: text,
  textStatus: text.isEmpty ? TextStatus.none : TextStatus.transcribed,
  english: 'I need to see a doctor',
  mode: RecordingMode.phrase,
  promptId: 'need-doctor',
  speaker: speakerId,
  durationSeconds: 1,
  recordedOn: CalendarDate(2026, 12, 14),
  appVersion: '1.0.0',
);

void main() {
  late Directory root;
  late AppServices services;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('ui');
    final pack = LanguagePack.parse(File('assets/languages/karenni.json').readAsStringSync());
    services = AppServices(
      packs: [pack],
      pack: pack,
      store: await CollectionStore.open(Directory('${root.path}/collection')),
      models: ModelStore(Directory('${root.path}/models')),
      scratch: await Directory('${root.path}/scratch').create(),
      settingsFile: File('${root.path}/settings.json'),
      settings: const AppSettings(),
      recorder: SilentRecorder(),
    );
  });

  tearDown(() => root.delete(recursive: true));

  Widget app(Widget home) => ServicesScope(
    services: services,
    switchPack: (_) async {},
    child: MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: home,
    ),
  );

  testWidgets('home offers the six areas', (tester) async {
    await tester.pumpWidget(app(const HomeScreen()));
    for (final label in ['Phrasebook', 'Record', 'Check', 'Speakers', 'Export', 'Settings']) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('phrasebook filters prompts by category', (tester) async {
    await tester.pumpWidget(app(const PhrasebookScreen()));
    expect(find.text('I need to see a doctor'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'School'));
    await tester.pump();

    expect(find.text('I need to see a doctor'), findsNothing);
    expect(find.text('What time does school start?'), findsOneWidget);
  });

  testWidgets('phrasebook search matches English', (tester) async {
    await tester.pumpWidget(app(const PhrasebookScreen()));
    await tester.enterText(find.byType(SearchBar), 'ambulance');
    await tester.pump();
    expect(find.text('I need an ambulance'), findsOneWidget);
    expect(find.text('Hello'), findsNothing);
  });

  testWidgets('registering needs the paper form confirmed, then stores a random id', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(const RegisterSpeakerScreen()));
    final idText = tester.widget<SelectableText>(find.byType(SelectableText)).data!;
    expect(RegExp(r'^spk-[0-9a-f]{6}$').hasMatch(idText), isTrue);

    final save = find.widgetWithText(FilledButton, 'Save');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tester.tap(find.text('Used to train speech and translation tools'));
    await tester.tap(find.text('The paper form is signed and shows this number'));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(save);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });

    final speaker = services.store.speaker(idText)!;
    expect(speaker.scopes, {ConsentScope.training});
    expect(speaker.variety, 'unknown');
    expect(speaker.hasConsentAudio, isFalse);
  });

  testWidgets('speakers list shows withdrawn speakers as withdrawn', (tester) async {
    await tester.runAsync(() async {
      await services.store.registerSpeaker(
        Speaker(
          id: 'spk-0abc01',
          variety: 'kyu',
          scopes: const {ConsentScope.phrasebook},
          hasConsentAudio: false,
          consentedOn: CalendarDate(2026, 12, 14),
        ),
      );
      await services.store.withdraw('spk-0abc01');
    });
    await tester.pumpWidget(app(const SpeakersScreen()));
    expect(find.text('spk-0abc01'), findsOneWidget);
    expect(find.text('Withdrawn'), findsOneWidget);
  });

  Future<void> addRecording(WidgetTester tester, Recording recording) => tester.runAsync(() async {
    final clip = File('${root.path}/scratch/${recording.id}.wav')..writeAsBytesSync(silentWav());
    await services.store.addRecording(recording, clip);
  });

  /// Lets file work started by a tap finish, as widget tests run on a fake clock.
  Future<void> settleFiles(WidgetTester tester) async {
    for (var round = 0; round < 10; round++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
  }

  void useTallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> register(WidgetTester tester, Speaker speaker) =>
      tester.runAsync(() => services.store.registerSpeaker(speaker));

  testWidgets('phrasebook offers playback only of speakers who allowed it', (tester) async {
    await register(tester, speaker('spk-aaaaaa', scopes: {ConsentScope.phrasebook}));
    await register(tester, speaker('spk-bbbbbb', scopes: {ConsentScope.training}));
    await addRecording(tester, recording('r1', 'spk-aaaaaa', text: 'ꤊꤢ'));
    await addRecording(tester, recording('r2', 'spk-bbbbbb'));

    await tester.pumpWidget(app(const PhrasebookScreen()));

    expect(find.text('ꤊꤢ'), findsOneWidget);
    final doctor = find.ancestor(of: find.text('I need to see a doctor'), matching: find.byType(ListTile));
    expect(find.descendant(of: doctor, matching: find.byType(PlayButton)), findsOneWidget);
    expect(find.descendant(of: doctor, matching: find.byType(Badge)), findsOneWidget);
    expect(tester.widget<Badge>(find.descendant(of: doctor, matching: find.byType(Badge))).isLabelVisible, isFalse);
  });

  testWidgets('record asks for a speaker, then a mode, then a phrase', (tester) async {
    await register(tester, speaker('spk-aaaaaa'));
    await tester.pumpWidget(app(const RecordStartScreen()));

    expect(find.text('Who is speaking?'), findsOneWidget);
    await tester.tap(find.text('spk-aaaaaa'));
    await tester.pumpAndSettle();

    for (final mode in ['Say a phrase', 'Read aloud', 'Translate', 'Free speech']) {
      expect(find.text(mode), findsOneWidget);
    }
    await tester.tap(find.text('Say a phrase'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I need an ambulance'));
    await tester.pumpAndSettle();

    expect(find.text('I need an ambulance'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Save');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
  });

  testWidgets('read mode says when there is nothing to read yet', (tester) async {
    await register(tester, speaker('spk-aaaaaa'));
    await tester.pumpWidget(app(const RecordStartScreen()));
    await tester.tap(find.text('spk-aaaaaa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read aloud'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing to read in Kayah Li yet.'), findsOneWidget);
  });

  testWidgets('translate mode carries the typed English to the recorder', (tester) async {
    useTallView(tester);
    await register(tester, speaker('spk-aaaaaa'));
    await tester.pumpWidget(app(const RecordStartScreen()));
    await tester.tap(find.text('spk-aaaaaa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Translate'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Where is the bus stop?');
    await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    await tester.pumpAndSettle();
    expect(find.text('Where is the bus stop?'), findsOneWidget);
  });

  testWidgets('a validator checks others\' recordings until none are left', (tester) async {
    await register(tester, speaker('spk-aaaaaa'));
    await register(tester, speaker('spk-bbbbbb'));
    await addRecording(tester, recording('r1', 'spk-aaaaaa', text: 'ꤊꤢ'));

    await tester.pumpWidget(app(const ValidateStartScreen()));
    await tester.tap(find.text('spk-bbbbbb'));
    await tester.pumpAndSettle();
    expect(find.text('ꤊꤢ'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'ꤊꤢꤧ');
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(FilledButton, 'Good'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();

    expect(find.text('Nothing to check.'), findsOneWidget);
    expect(services.store.recordings.single.text, 'ꤊꤢꤧ');
    expect(services.store.validations.single.validator, 'spk-bbbbbb');
  });

  testWidgets('export summarises what the zip will hold', (tester) async {
    await register(tester, speaker('spk-aaaaaa'));
    await register(tester, speaker('spk-bbbbbb'));
    await addRecording(tester, recording('r1', 'spk-aaaaaa'));
    await addRecording(tester, recording('r2', 'spk-bbbbbb'));
    await tester.runAsync(() => services.store.withdraw('spk-bbbbbb'));

    await tester.pumpWidget(app(const ExportScreen()));
    expect(find.text('1 recordings · 1 speakers · 1 withdrawn'), findsOneWidget);
  });

  testWidgets('settings switch the script and label the model\'s training language', (tester) async {
    await tester.pumpWidget(app(const SettingsScreen()));
    expect(find.text('Trained on Western Kayah only.'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    expect(find.text('Choose these files: model.int8.onnx, tokens.txt'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Latin'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    expect(services.script.value, 'Latn');
  });

  testWidgets('withdrawing by typed number asks first, then deletes', (tester) async {
    await register(tester, speaker('spk-0abc01'));
    await addRecording(tester, recording('r1', 'spk-0abc01'));
    await tester.pumpWidget(app(const SpeakersScreen()));

    await tester.tap(find.byTooltip('Withdraw a speaker'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'nonsense');
    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(find.text('That is not a speaker number'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '0ABC01');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.textContaining('This deletes 1 recording'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Withdraw'));
    await settleFiles(tester);
    expect(services.store.speaker('spk-0abc01')!.withdrawn, isTrue);
    expect(services.store.recordings, isEmpty);
  });

  testWidgets('a recorded phrase is saved with its typed text', (tester) async {
    useTallView(tester);
    await register(tester, speaker('spk-aaaaaa'));
    await tester.pumpWidget(app(const RecordStartScreen()));
    await tester.tap(find.text('spk-aaaaaa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Say a phrase'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I need an ambulance'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Record'));
    await settleFiles(tester);
    await tester.tap(find.byTooltip('Stop'));
    await settleFiles(tester);
    await tester.enterText(find.byType(TextField), ' ꤊꤢ ');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settleFiles(tester);

    final saved = services.store.recordings.single;
    expect(saved.promptId, 'need-ambulance');
    expect(saved.english, 'I need an ambulance');
    expect(saved.text, 'ꤊꤢ');
    expect(saved.textStatus, TextStatus.transcribed);
    expect(saved.mode, RecordingMode.phrase);
    expect(saved.durationSeconds, closeTo(1.5, 1e-9));
    expect(services.store.audioFile(saved.id).existsSync(), isTrue);
  });

  testWidgets('the app starts on the home screen with its own theme', (tester) async {
    await tester.pumpWidget(RlpApp(services: services));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Phrasebook'), findsOneWidget);
  });
}
