import 'dart:convert';
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/app.dart';
import 'package:rlp_app/app_services.dart';
import 'package:rlp_app/data/app_settings.dart';
import 'package:rlp_app/data/backend_link.dart';
import 'package:rlp_app/data/collection_store.dart';
import 'package:rlp_app/data/installed_packs.dart';
import 'package:rlp_app/data/speaker_picture_store.dart';
import 'package:rlp_app/data/sync_ledger.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/join_code.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/domain/record_cue.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/speaker.dart';
import 'package:rlp_app/domain/validation.dart';
import 'package:rlp_app/domain/speaker_picture.dart';
import 'package:rlp_app/domain/upload_item.dart';
import 'package:rlp_app/l10n/app_localizations.dart';
import 'package:rlp_app/services/model_store.dart';
import 'package:rlp_app/services/pack_installer.dart';
import 'package:rlp_app/services/scratch_space.dart';
import 'package:rlp_app/services/sync_client.dart';
import 'package:rlp_app/ui/add_language_screen.dart';
import 'package:rlp_app/ui/export_screen.dart';
import 'package:rlp_app/ui/home_screen.dart';
import 'package:rlp_app/ui/phrasebook_screen.dart';
import 'package:rlp_app/ui/point_screen.dart';
import 'package:rlp_app/ui/record_clip_screen.dart';
import 'package:rlp_app/ui/record_screens.dart';
import 'package:rlp_app/ui/register_speaker_screen.dart';
import 'package:rlp_app/ui/settings_screen.dart';
import 'package:rlp_app/ui/speaker_badge.dart';
import 'package:rlp_app/ui/speakers_screen.dart';
import 'package:rlp_app/ui/uploads_screen.dart';
import 'package:rlp_app/ui/common.dart';
import 'package:rlp_app/ui/validate_screen.dart';

import '../support/fakes.dart';
import '../support/packs.dart';
import '../support/wav_fixture.dart';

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
  late CopyingSharer sharer;
  late SilentRecorder recorder;
  late LanguagePack pack;
  late InstalledPack installed;
  late FakePackInstaller installer;
  late FakeBackendLink link;
  late int connections;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('ui');
    connections = 0;
    installed = karenniInstalled();
    pack = installed.pack;
    services = AppServices(
      packs: [pack],
      installed: installed,
      installer: installer = FakePackInstaller(),
      store: await CollectionStore.open(Directory('${root.path}/collection')),
      ledger: await SyncLedger.open(File('${root.path}/collection/sync.json')),
      pictures: await SpeakerPictureStore.open(File('${root.path}/collection/pictures.json'), speakers: const {}),
      models: ModelStore(Directory('${root.path}/models')),
      scratch: await ScratchSpace.open(Directory('${root.path}/temporary')),
      settingsFile: File('${root.path}/settings.json'),
      settings: const AppSettings(),
      link: link = FakeBackendLink(),
      recorder: recorder = SilentRecorder(),
      player: PathPlayer(),
      sharer: sharer = CopyingSharer(Directory('${root.path}/temporary')),
      connect: (credentials) {
        connections++;
        return SyncClient(credentials);
      },
    );
  });

  tearDown(() => root.delete(recursive: true));

  final pointGrid = find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable));

  Widget app(
    Widget home, {
    Future<void> Function(String packId)? switchPack,
    List<String> unreadablePacks = const [],
    SecretStore? secrets,
  }) => ServicesScope(
    services: services,
    secrets: secrets ?? MemorySecretStore(),
    switchPack: switchPack ?? (_) async {},
    unreadablePacks: ValueNotifier(unreadablePacks),
    child: MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: home,
    ),
  );

  testWidgets('home offers the phrasebook, point, record and check, and no volunteer tools', (tester) async {
    await tester.pumpWidget(app(const HomeScreen()));
    for (final label in ['Phrasebook', 'Point', 'Record', 'Check']) {
      expect(find.text(label), findsOneWidget);
    }
    for (final label in ['Speakers', 'Export', 'Uploads', 'Settings']) {
      expect(find.text(label), findsNothing);
    }
  });

  testWidgets('phrasebook offers a chip per pack topic, in pack order', (tester) async {
    await tester.pumpWidget(app(const PhrasebookScreen()));
    final labels = [
      for (final chip in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip))) ((chip.label as Text).data!),
    ];
    expect(labels, ['All', for (final topic in pack.topics) topic.english]);
  });

  void useEditedPack(
    void Function(Map<String, dynamic> json) edit, {
    AppSettings settings = const AppSettings(),
    Directory? directory,
  }) {
    final json = jsonDecode(karenniJson()) as Map<String, dynamic>;
    edit(json);
    final edited = LanguagePack.parse(jsonEncode(json));
    services = AppServices(
      packs: [edited],
      installed: InstalledPack(pack: edited, source: karenniSource, directory: directory ?? karenniDirectory),
      installer: installer,
      store: services.store,
      ledger: services.ledger,
      pictures: services.pictures,
      models: services.models,
      scratch: services.scratch,
      settingsFile: services.settingsFile,
      settings: settings,
      link: link,
      recorder: recorder,
      sharer: sharer,
    );
  }

  /// Gives the pack an agreed explanation in each variety, with a made-up recording listed for each.
  void useAgreedExplanation(Map<String, dynamic> json) {
    const languages = ['kyu', 'eky', 'pdu'];
    (json['files'] as List).addAll([
      for (final language in languages) {'path': 'consent/$language.wav', 'bytes': 64, 'sha256': '0' * 64},
    ]);
    json['consent_explanation'] = {
      'version': 'agreed-1',
      'english': 'A made-up explanation in English.',
      'languages': {
        for (final language in languages)
          language: {'text': 'Made-up explanation for $language', 'audio': 'consent/$language.wav'},
      },
    };
  }

  void addCountryPrompts(Map<String, dynamic> json) {
    json['regions'] = [
      {'code': 'NZ', 'name': 'New Zealand'},
      {'code': 'AU', 'name': 'Australia'},
    ];
    (json['prompts'] as List).addAll([
      {
        'id': 'test-line-nz',
        'topic': 'health',
        'english': 'Ring the test line NZ',
        'text': {},
        'source': 'rlp',
        'regions': ['NZ'],
      },
      {
        'id': 'test-line-au',
        'topic': 'health',
        'english': 'Ring the test line AU',
        'text': {},
        'source': 'rlp',
        'regions': ['AU'],
      },
    ]);
  }

  testWidgets('home leaves out Point when the pack has no pictures', (tester) async {
    useEditedPack((json) {
      for (final prompt in json['prompts'] as List) {
        (prompt as Map).remove('picture');
      }
    });
    await tester.pumpWidget(app(const HomeScreen()));
    expect(find.text('Point'), findsNothing);
  });

  testWidgets('point draws a library picture from the app and a pack picture from the pack\'s files', (tester) async {
    final directory = Directory('${root.path}/pack')..createSync();
    final png = File('assets/pictures/speakers/bird.png');
    File('${directory.path}/pictures/own.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png.readAsBytesSync());
    useEditedPack(directory: directory, (json) {
      (json['files'] as List).add({'path': 'pictures/own.png', 'bytes': png.lengthSync(), 'sha256': '0' * 64});
      (json['sources'] as List).add({'id': 'own', 'name': 'Made-up photos', 'licence': 'CC0-1.0'});
      final clock = (json['prompts'] as List).firstWhere((prompt) => prompt['id'] == 'clock') as Map;
      clock['picture'] = {'file': 'pictures/own.png', 'source': 'own', 'credit': 'A made-up photo'};
    });
    await tester.pumpWidget(app(const PointScreen()));

    Image imageIn(String id) =>
        tester.widget<Image>(find.descendant(of: find.byKey(ValueKey(id)), matching: find.byType(Image)));
    await tester.scrollUntilVisible(find.byKey(const ValueKey('clock')), 300, scrollable: pointGrid);
    expect((imageIn('clock').image as FileImage).file.path, '${directory.path}/pictures/own.png');
    await tester.scrollUntilVisible(find.byKey(const ValueKey('ambulance')), -300, scrollable: pointGrid);
    expect((imageIn('ambulance').image as AssetImage).assetName, 'assets/pictures/photos/ambulance.jpg');
  });

  testWidgets('point draws a picture as an image filling its tile', (tester) async {
    await tester.pumpWidget(app(const PointScreen()));
    final tile = find.byKey(const ValueKey('clock'));
    await tester.scrollUntilVisible(tile, 300, scrollable: pointGrid);
    final image = tester.widget<Image>(find.descendant(of: tile, matching: find.byType(Image)));
    expect(image.fit, BoxFit.cover);
    expect(image.semanticLabel, 'Clock');
  });

  testWidgets('a topic chip also shows the topic name in the chosen script', (tester) async {
    useEditedPack((json) => ((json['topics'] as List).first as Map<String, dynamic>)['text'] = {'Kali': 'ꤊꤢ'});
    final first = services.pack.topics.first.english;

    await tester.pumpWidget(app(const PhrasebookScreen()));

    final chip = find.ancestor(of: find.text(first), matching: find.byType(ChoiceChip));
    expect(find.descendant(of: chip, matching: find.text('ꤊꤢ')), findsOneWidget);
  });

  testWidgets('phrasebook shows prompts for every country and the chosen one, defaulting to the first', (tester) async {
    useEditedPack(addCountryPrompts);
    await tester.pumpWidget(app(const PhrasebookScreen()));
    await tester.enterText(find.byType(SearchBar), 'doctor');
    await tester.pump();
    expect(find.text('I need to see a doctor'), findsOneWidget);
    await tester.enterText(find.byType(SearchBar), 'Ring the test line');
    await tester.pump();
    expect(find.text('Ring the test line NZ'), findsOneWidget);
    expect(find.text('Ring the test line AU'), findsNothing);
  });

  testWidgets('settings choose the country, which the record list follows', (tester) async {
    useEditedPack(addCountryPrompts);
    await tester.pumpWidget(app(const SettingsScreen()));
    final chooser = find.byType(DropdownMenu<String>);
    expect(tester.widget<DropdownMenu<String>>(chooser).dropdownMenuEntries.map((entry) => entry.label), [
      'New Zealand',
      'Australia',
    ]);
    await tester.runAsync(() => tester.widget<DropdownMenu<String>>(chooser).onSelected!('AU') as Future<void>);
    expect(services.region.value, 'AU');
    expect((await tester.runAsync(() => AppSettings.load(services.settingsFile)))!.region, 'AU');

    await tester.pumpWidget(app(PromptPickerScreen(speaker: speaker('spk-00aa11'), onChangeSpeaker: () {})));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(find.text('Ring the test line AU'), find.byType(ListView), const Offset(0, -3000));
    expect(find.text('Ring the test line NZ'), findsNothing);
  });

  testWidgets('phrasebook filters prompts by topic', (tester) async {
    await tester.pumpWidget(app(const PhrasebookScreen()));
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Health'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Health'));
    await tester.pump();
    expect(find.text('I need to see a doctor'), findsOneWidget);

    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'School'));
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

  testWidgets('phrasebook search matches words in any order', (tester) async {
    await tester.pumpWidget(app(const PhrasebookScreen()));
    await tester.enterText(find.byType(SearchBar), 'child sick');
    await tester.pump();
    expect(find.text('My child is sick'), findsOneWidget);
    expect(find.text('Hello'), findsNothing);
  });

  testWidgets('point search shows only the matching pictures', (tester) async {
    await tester.pumpWidget(app(const PointScreen()));
    await tester.enterText(find.byType(SearchBar), 'thermometers');
    await tester.pump();
    expect(find.byKey(const ValueKey('thermometer')), findsOneWidget);
    expect(find.byKey(const ValueKey('clock')), findsNothing);
  });

  testWidgets('each search screen says when nothing matches', (tester) async {
    for (final screen in [
      const PhrasebookScreen(),
      const PointScreen(),
      PromptPickerScreen(speaker: speaker('spk-00aa11'), onChangeSpeaker: () {}),
    ]) {
      await tester.pumpWidget(app(screen));
      expect(find.text('Nothing matches'), findsNothing);
      await tester.enterText(find.byType(SearchBar), 'zzzz');
      await tester.pump();
      expect(find.text('Nothing matches'), findsOneWidget, reason: '${screen.runtimeType}');
    }
  });

  testWidgets('point filters pictures by topic', (tester) async {
    await tester.pumpWidget(app(const PointScreen()));
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Pharmacy'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Pharmacy'));
    await tester.pump();
    expect(find.byKey(const ValueKey('clock')), findsNothing);
    expect(find.byKey(const ValueKey('thermometer')), findsOneWidget);
  });

  testWidgets('the record list searches and filters by topic', (tester) async {
    await tester.pumpWidget(app(PromptPickerScreen(speaker: speaker('spk-00aa11'), onChangeSpeaker: () {})));
    await tester.enterText(find.byType(SearchBar), 'child sick');
    await tester.pump();
    expect(find.text('My child is sick'), findsOneWidget);
    expect(find.text('Hello'), findsNothing);

    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'School'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'School'));
    await tester.pump();
    expect(find.text('My child is sick'), findsNothing);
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
    final clip = File('${services.scratch.clips.path}/${recording.id}.wav')..writeAsBytesSync(silentWav());
    await services.store.addRecording(recording, clip);
  });

  /// Lets file work started by a tap finish, as widget tests run on a fake clock.
  Future<void> settleFiles(WidgetTester tester) async {
    for (var round = 0; round < 10; round++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
  }

  /// Lets file work started by a tap run until [done] holds, failing if it never does.
  Future<void> settleUntil(WidgetTester tester, bool Function() done) async {
    for (var round = 0; round < 200 && !done(); round++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(done(), isTrue, reason: 'file work did not finish');
  }

  void useTallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> register(WidgetTester tester, Speaker speaker) =>
      tester.runAsync(() => services.store.registerSpeaker(speaker));

  Future<void> openVolunteerTool(WidgetTester tester, String label) async {
    await tester.tap(find.text('Volunteers and settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('home\'s volunteer entry opens speakers, export, uploads and settings', (tester) async {
    final screens = {
      'Speakers': SpeakersScreen,
      'Export': ExportScreen,
      'Uploads': UploadsScreen,
      'Settings': SettingsScreen,
    };
    for (final MapEntry(key: label, value: screen) in screens.entries) {
      useTallView(tester);
      await tester.pumpWidget(app(const HomeScreen()));
      await openVolunteerTool(tester, label);
      expect(find.byType(screen), findsOneWidget, reason: label);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('point shows a picture for every phrase that has one', (tester) async {
    await tester.pumpWidget(app(const PointScreen()));
    final position = tester.state<ScrollableState>(pointGrid).position;
    final shown = <String>{};
    while (true) {
      for (final tile in find.byType(Card).evaluate()) {
        final id = (tile.widget.key! as ValueKey<String>).value;
        final english = pack.prompts.firstWhere((prompt) => prompt.id == id).english;
        expect(find.descendant(of: find.byKey(ValueKey(id)), matching: find.bySemanticsLabel(english)), findsOneWidget);
        shown.add(id);
      }
      if (position.pixels >= position.maxScrollExtent) break;
      await tester.drag(pointGrid, const Offset(0, -300));
      await tester.pump();
    }
    expect(shown, {
      for (final prompt in pack.prompts)
        if (prompt.picture != null) prompt.id,
    });
  });

  testWidgets('tapping a picture shows its phrase large and plays its recording', (tester) async {
    await register(tester, speaker('spk-aaaaaa', scopes: {ConsentScope.phrasebook}));
    await addRecording(tester, recording('r1', 'spk-aaaaaa', text: 'ꤊꤢ'));
    useEditedPack((json) {
      final doctor = (json['prompts'] as List).firstWhere((prompt) => (prompt as Map)['id'] == 'need-doctor') as Map;
      doctor['picture'] = {'library': 'thermometer.jpg'};
    });
    await tester.pumpWidget(app(const PointScreen()));

    await tester.scrollUntilVisible(find.byKey(const ValueKey('need-doctor')), 400, scrollable: pointGrid);
    await tester.tap(find.byKey(const ValueKey('need-doctor')));
    await tester.pumpAndSettle();

    expect(find.text('I need to see a doctor'), findsOneWidget);
    expect(find.text('ꤊꤢ'), findsOneWidget);
    expect(find.byType(PlayButton), findsOneWidget);
  });

  testWidgets('a picture plays no recording from a speaker who did not allow phrasebook use', (tester) async {
    await register(tester, speaker('spk-bbbbbb', scopes: {ConsentScope.training}));
    await addRecording(tester, recording('r2', 'spk-bbbbbb', text: 'ꤊꤢ'));
    useEditedPack((json) {
      final doctor = (json['prompts'] as List).firstWhere((prompt) => (prompt as Map)['id'] == 'need-doctor') as Map;
      doctor['picture'] = {'library': 'thermometer.jpg'};
    });
    await tester.pumpWidget(app(const PointScreen()));

    await tester.scrollUntilVisible(find.byKey(const ValueKey('need-doctor')), 400, scrollable: pointGrid);
    await tester.tap(find.byKey(const ValueKey('need-doctor')));
    await tester.pumpAndSettle();

    expect(find.byType(PlayButton), findsNothing);
    expect(find.text('ꤊꤢ'), findsNothing);
  });

  testWidgets('phrasebook offers playback only of speakers who allowed it', (tester) async {
    await register(tester, speaker('spk-aaaaaa', scopes: {ConsentScope.phrasebook}));
    await register(tester, speaker('spk-bbbbbb', scopes: {ConsentScope.training}));
    await addRecording(tester, recording('r1', 'spk-aaaaaa', text: 'ꤊꤢ'));
    await addRecording(tester, recording('r2', 'spk-bbbbbb'));

    await tester.pumpWidget(app(const PhrasebookScreen()));
    await tester.enterText(find.byType(SearchBar), 'see a doctor');
    await tester.pump();

    expect(find.text('ꤊꤢ'), findsOneWidget);
    final doctor = find.ancestor(of: find.text('I need to see a doctor'), matching: find.byType(ListTile));
    expect(find.descendant(of: doctor, matching: find.byType(PlayButton)), findsOneWidget);
    expect(find.descendant(of: doctor, matching: find.byType(Badge)), findsOneWidget);
    expect(tester.widget<Badge>(find.descendant(of: doctor, matching: find.byType(Badge))).isLabelVisible, isFalse);
  });

  testWidgets('phrasebook shows a check\'s correction until its checker withdraws', (tester) async {
    await register(tester, speaker('spk-aaaaaa', scopes: {ConsentScope.phrasebook, ConsentScope.training}));
    await register(tester, speaker('spk-bbbbbb', scopes: {ConsentScope.training}));
    await addRecording(tester, recording('r1', 'spk-aaaaaa', text: 'ꤊꤢ'));
    await tester.runAsync(
      () => services.store.addValidation(
        const Validation(recording: 'r1', validator: 'spk-bbbbbb', verdict: Verdict.bad, correctedText: 'ꤊꤢꤧ'),
      ),
    );

    await tester.pumpWidget(app(const PhrasebookScreen()));
    await tester.enterText(find.byType(SearchBar), 'see a doctor');
    await tester.pump();
    expect(find.text('ꤊꤢꤧ'), findsOneWidget);

    await tester.runAsync(() => services.store.withdraw('spk-bbbbbb'));
    await tester.pumpWidget(app(const PhrasebookScreen()));
    await tester.enterText(find.byType(SearchBar), 'see a doctor');
    await tester.pump();
    expect(find.text('ꤊꤢ'), findsOneWidget);
    expect(find.text('ꤊꤢꤧ'), findsNothing);
  });

  testWidgets('after choosing a speaker, record shows only their count and badges', (tester) async {
    await register(tester, speaker('spk-aaaaaa'));
    await register(tester, speaker('spk-bbbbbb'));
    for (final (index, prompt) in pack.prompts.take(25).indexed) {
      await addRecording(tester, recording('a$index', 'spk-aaaaaa').copyWith(promptId: prompt.id));
    }
    await addRecording(tester, recording('b1', 'spk-bbbbbb'));
    await tester.pumpWidget(app(const RecordStartScreen()));
    expect(find.textContaining('items recorded'), findsNothing);

    await tester.tap(find.text('spk-aaaaaa'));
    await tester.pumpAndSettle();

    expect(find.text('25 of 653 items recorded'), findsOneWidget);
    expect(find.byTooltip('10 items: earned'), findsOneWidget);
    expect(find.descendant(of: find.byTooltip('10 items: earned'), matching: find.byIcon(Icons.star)), findsOneWidget);
    expect(find.byTooltip('25 items: earned'), findsOneWidget);
    expect(find.byTooltip('50 items: not yet'), findsOneWidget);
    expect(find.byTooltip('All 653 items: not yet'), findsOneWidget);
    expect(find.text('1 of 653 items recorded'), findsNothing);
  });

  testWidgets('record\'s count goes up on coming back from a recording', (tester) async {
    useTallView(tester);
    await register(tester, speaker('spk-aaaaaa'));
    await tester.pumpWidget(app(const RecordStartScreen()));
    await tester.tap(find.text('spk-aaaaaa'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 653 items recorded'), findsOneWidget);

    await tester.tap(find.text('Say a phrase'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(SearchBar), 'need ambulance');
    await tester.pump();
    await tester.tap(find.text('I need an ambulance'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Record'));
    await settleFiles(tester);
    await tester.tap(find.byTooltip('Stop'));
    await settleFiles(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settleUntil(tester, () => services.store.recordings.length == 1);
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('1 of 653 items recorded'), findsOneWidget);
  });

  testWidgets('recording every item earns the All badge', (tester) async {
    useEditedPack((json) {
      final first = (json['topics'] as List).first as Map<String, dynamic>;
      json['topics'] = [first];
      (json['prompts'] as List).removeWhere((prompt) => (prompt as Map)['topic'] != first['id']);
    });
    final prompts = services.pack.prompts;
    await register(tester, speaker('spk-aaaaaa'));
    for (final (index, prompt) in prompts.indexed) {
      await addRecording(tester, recording('a$index', 'spk-aaaaaa').copyWith(promptId: prompt.id));
    }
    await tester.pumpWidget(app(const RecordStartScreen()));
    await tester.tap(find.text('spk-aaaaaa'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('All ${prompts.length} items: earned'), findsOneWidget);
  });

  testWidgets('the All badge shows the pack\'s completion badge', (tester) async {
    useEditedPack((json) {
      final first = (json['topics'] as List).first as Map<String, dynamic>;
      json['topics'] = [first];
      (json['prompts'] as List).removeWhere((prompt) => (prompt as Map)['topic'] != first['id']);
      json['badges'] = [
        {'library': 'clock.jpg'},
      ];
      json['completion_badge'] = {'library': 'thermometer.jpg'};
    });
    final prompts = services.pack.prompts;
    await register(tester, speaker('spk-aaaaaa'));
    for (final (index, prompt) in prompts.indexed) {
      await addRecording(tester, recording('a$index', 'spk-aaaaaa').copyWith(promptId: prompt.id));
    }
    await tester.pumpWidget(app(const RecordStartScreen()));
    await tester.tap(find.text('spk-aaaaaa'));
    await tester.pumpAndSettle();

    final all = find.byTooltip('All ${prompts.length} items: earned');
    expect(
      find.descendant(
        of: all,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Image && (widget.image as AssetImage).assetName == 'assets/pictures/photos/thermometer.jpg',
        ),
      ),
      findsOneWidget,
    );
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
    await tester.dragUntilVisible(find.text('I need an ambulance'), find.byType(ListView), const Offset(0, -300));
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
    await tester.runAsync(() => tester.tap(find.widgetWithText(FilledButton, 'Good')));
    await settleUntil(tester, () => services.store.validations.isNotEmpty);
    await tester.pump();

    expect(find.text('Nothing to check.'), findsOneWidget);
    expect(services.store.checkedRecordings.single.text, 'ꤊꤢꤧ');
    expect(services.store.validations.single.validator, 'spk-bbbbbb');
  });

  testWidgets('checking offers only speakers who allowed training or sharing, and recording offers every speaker', (
    tester,
  ) async {
    await register(tester, speaker('spk-aaaaaa', scopes: {ConsentScope.phrasebook}));
    await register(tester, speaker('spk-bbbbbb', scopes: {ConsentScope.share}));

    await tester.pumpWidget(app(const ValidateStartScreen()));
    expect(find.text('spk-aaaaaa'), findsNothing);
    expect(find.text('spk-bbbbbb'), findsOneWidget);

    await tester.pumpWidget(app(const RecordStartScreen()));
    expect(find.text('spk-aaaaaa'), findsOneWidget);
    expect(find.text('spk-bbbbbb'), findsOneWidget);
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
    useTallView(tester);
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
    await tester.pump();
    IconButton withdrawButton() =>
        tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.person_remove).first);
    expect(withdrawButton().onPressed, isNull, reason: 'withdraw stays disabled while a withdrawal runs');

    await settleUntil(tester, () => withdrawButton().onPressed != null);
    expect(services.store.speaker('spk-0abc01')!.withdrawn, isTrue);
    expect(services.store.recordings, isEmpty);
  });

  testWidgets('the record list shows how many phrases the speaker has recorded', (tester) async {
    await register(tester, speaker('spk-aaaaaa'));
    await register(tester, speaker('spk-bbbbbb'));
    await addRecording(tester, recording('r1', 'spk-aaaaaa'));
    await addRecording(tester, recording('r2', 'spk-aaaaaa'));
    await addRecording(tester, recording('r3', 'spk-bbbbbb').copyWith(promptId: 'need-ambulance'));
    await tester.pumpWidget(app(PromptPickerScreen(speaker: speaker('spk-aaaaaa'), onChangeSpeaker: () {})));

    expect(find.text('1 of 653 items recorded'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 1 / 653);
  });

  testWidgets('a withdrawn speaker\'s recordings leave their count, and no one else\'s', (tester) async {
    await register(tester, speaker('spk-aaaaaa'));
    await register(tester, speaker('spk-bbbbbb'));
    await addRecording(tester, recording('r1', 'spk-aaaaaa'));
    await addRecording(tester, recording('r2', 'spk-bbbbbb'));
    await tester.runAsync(() => services.store.withdraw('spk-aaaaaa'));

    await tester.pumpWidget(app(PromptPickerScreen(speaker: speaker('spk-aaaaaa'), onChangeSpeaker: () {})));
    expect(find.text('0 of 653 items recorded'), findsOneWidget);
    await tester.pumpWidget(app(PromptPickerScreen(speaker: speaker('spk-bbbbbb'), onChangeSpeaker: () {})));
    expect(find.text('1 of 653 items recorded'), findsOneWidget);
  });

  Future<void> recordTenthItem(WidgetTester tester) async {
    useTallView(tester);
    await register(tester, speaker('spk-aaaaaa'));
    final ids = pack.prompts.map((prompt) => prompt.id).where((id) => id != 'need-ambulance').take(9);
    for (final (index, id) in ids.indexed) {
      await addRecording(tester, recording('r$index', 'spk-aaaaaa').copyWith(promptId: id));
    }
    await tester.pumpWidget(app(PromptPickerScreen(speaker: speaker('spk-aaaaaa'), onChangeSpeaker: () {})));
    expect(find.text('9 of 653 items recorded'), findsOneWidget);
    await tester.enterText(find.byType(SearchBar), 'need ambulance');
    await tester.pump();
    await tester.tap(find.text('I need an ambulance'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Record'));
    await settleFiles(tester);
    await tester.tap(find.byTooltip('Stop'));
    await settleFiles(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settleUntil(tester, () => services.store.recordings.length == 10);
    await tester.pump(const Duration(milliseconds: 750));
  }

  testWidgets('recording a tenth item celebrates the milestone with confetti', (tester) async {
    await recordTenthItem(tester);

    expect(find.text('10 of 653 items recorded'), findsOneWidget);
    expect(find.text('You have recorded 10 items. Thank you!'), findsOneWidget);
    expect(find.byKey(const ValueKey('confetti')), findsOneWidget);
    expect(find.text('Saved'), findsNothing);
    expect(
      tester.getSemantics(find.bySemanticsLabel('You have recorded 10 items. Thank you!').first),
      isSemantics(namesRoute: true, scopesRoute: true, label: 'You have recorded 10 items. Thank you!'),
    );

    await tester.tap(find.text('Keep going'));
    await tester.pumpAndSettle();
    expect(find.text('You have recorded 10 items. Thank you!'), findsNothing);
  });

  void addBadges(Map<String, dynamic> json) => json['badges'] = [
    {'library': 'clock.jpg'},
    {'library': 'thermometer.jpg'},
  ];

  Finder imageOf(String file) => find.byWidgetPredicate(
    (widget) => widget is Image && widget.image is AssetImage && (widget.image as AssetImage).assetName == file,
  );

  testWidgets('earned badges show the pack\'s symbols in turn, and locked ones a lock', (tester) async {
    useEditedPack(addBadges);
    await register(tester, speaker('spk-aaaaaa'));
    for (final (index, prompt) in pack.prompts.take(25).indexed) {
      await addRecording(tester, recording('a$index', 'spk-aaaaaa').copyWith(promptId: prompt.id));
    }
    await tester.pumpWidget(app(const RecordStartScreen()));
    await tester.tap(find.text('spk-aaaaaa'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: find.byTooltip('10 items: earned'), matching: imageOf('assets/pictures/photos/clock.jpg')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byTooltip('25 items: earned'),
        matching: imageOf('assets/pictures/photos/thermometer.jpg'),
      ),
      findsOneWidget,
    );
    expect(find.descendant(of: find.byTooltip('50 items: not yet'), matching: find.byType(Image)), findsNothing);
    expect(find.byIcon(Icons.star), findsNothing);
  });

  testWidgets('a milestone celebrates with the pack\'s symbol for it', (tester) async {
    useEditedPack(addBadges);
    await recordTenthItem(tester);
    expect(imageOf('assets/pictures/photos/clock.jpg'), findsOneWidget);
  });

  testWidgets('recording the last item celebrates with the pack\'s completion badge', (tester) async {
    useTallView(tester);
    useEditedPack((json) {
      json['topics'] = [
        for (final topic in json['topics'] as List)
          if ((topic as Map)['id'] == 'health') topic,
      ];
      (json['prompts'] as List).removeWhere((prompt) => (prompt as Map)['topic'] != 'health');
      json['badges'] = [
        {'library': 'clock.jpg'},
      ];
      json['completion_badge'] = {'library': 'thermometer.jpg'};
    });
    final prompts = services.pack.prompts;
    await register(tester, speaker('spk-aaaaaa'));
    for (final (index, prompt) in prompts.where((prompt) => prompt.id != 'need-ambulance').indexed) {
      await addRecording(tester, recording('a$index', 'spk-aaaaaa').copyWith(promptId: prompt.id));
    }
    await tester.pumpWidget(app(PromptPickerScreen(speaker: speaker('spk-aaaaaa'), onChangeSpeaker: () {})));
    await tester.enterText(find.byType(SearchBar), 'need ambulance');
    await tester.pump();
    await tester.tap(find.text('I need an ambulance'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Record'));
    await settleFiles(tester);
    await tester.tap(find.byTooltip('Stop'));
    await settleFiles(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settleUntil(tester, () => services.store.recordings.length == prompts.length);
    await tester.pump(const Duration(milliseconds: 750));

    expect(find.text('You have recorded ${prompts.length} items. Thank you!'), findsOneWidget);
    expect(imageOf('assets/pictures/photos/thermometer.jpg'), findsOneWidget);
  });

  testWidgets('a milestone has no confetti when the phone asks for less motion', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await recordTenthItem(tester);

    expect(find.text('You have recorded 10 items. Thank you!'), findsOneWidget);
    expect(find.byKey(const ValueKey('confetti')), findsNothing);
  });

  /// The prompt the recording screen shows; null when it is closed.
  String? promptOnScreen(WidgetTester tester) {
    final screens = find.byType(RecordClipScreen);
    if (screens.evaluate().isEmpty) return null;
    return tester.widget<RecordClipScreen>(screens).cue.promptId;
  }

  Future<void> recordAndSave(WidgetTester tester) async {
    final before = services.store.recordings.length;
    await tester.tap(find.byTooltip('Record'));
    await settleFiles(tester);
    await tester.tap(find.byTooltip('Stop'));
    await settleFiles(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settleUntil(tester, () => services.store.recordings.length == before + 1);
    await tester.pumpAndSettle();
  }

  testWidgets('saving a phrase opens the next one the speaker has not recorded', (tester) async {
    useTallView(tester);
    await register(tester, speaker('spk-aaaaaa'));
    await addRecording(tester, recording('r1', 'spk-aaaaaa').copyWith(promptId: 'good-evening'));
    await tester.pumpWidget(app(PromptPickerScreen(speaker: speaker('spk-aaaaaa'), onChangeSpeaker: () {})));
    await tester.tap(find.text('Good morning'));
    await tester.pumpAndSettle();

    await recordAndSave(tester);

    expect(promptOnScreen(tester), 'goodbye');
  });

  testWidgets('the next phrase comes from the list as its search narrows it', (tester) async {
    useTallView(tester);
    await register(tester, speaker('spk-aaaaaa'));
    await tester.pumpWidget(app(PromptPickerScreen(speaker: speaker('spk-aaaaaa'), onChangeSpeaker: () {})));
    await tester.enterText(find.byType(SearchBar), 'doctor');
    await tester.pump();
    await tester.tap(find.text('I need to see a doctor'));
    await tester.pumpAndSettle();

    await recordAndSave(tester);

    expect(promptOnScreen(tester), 'gp-appointment');
  });

  testWidgets('the next phrase comes from the list as its topic narrows it, from the top after the last', (
    tester,
  ) async {
    useTallView(tester);
    await register(tester, speaker('spk-aaaaaa'));
    final health = [
      for (final prompt in pack.promptsIn(services.region.value))
        if (prompt.topic == 'health') prompt,
    ];
    await tester.pumpWidget(app(PromptPickerScreen(speaker: speaker('spk-aaaaaa'), onChangeSpeaker: () {})));
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Health'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Health'));
    await tester.pump();
    await tester.scrollUntilVisible(find.text(health.last.english), 300, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text(health.last.english));
    await tester.pumpAndSettle();

    await recordAndSave(tester);

    expect(promptOnScreen(tester), health.first.id);
  });

  testWidgets('saving the last unrecorded phrase in the list returns to the list', (tester) async {
    useTallView(tester);
    await register(tester, speaker('spk-aaaaaa'));
    await tester.pumpWidget(app(PromptPickerScreen(speaker: speaker('spk-aaaaaa'), onChangeSpeaker: () {})));
    await tester.enterText(find.byType(SearchBar), 'need ambulance');
    await tester.pump();
    await tester.tap(find.text('I need an ambulance'));
    await tester.pumpAndSettle();

    await recordAndSave(tester);

    expect(promptOnScreen(tester), isNull);
    expect(find.byType(PromptPickerScreen), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
  });

  testWidgets('back to list leaves the recording screen without saving', (tester) async {
    useTallView(tester);
    await register(tester, speaker('spk-aaaaaa'));
    await tester.pumpWidget(app(PromptPickerScreen(speaker: speaker('spk-aaaaaa'), onChangeSpeaker: () {})));
    await tester.tap(find.text('Good morning'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Record'));
    await settleFiles(tester);
    await tester.tap(find.byTooltip('Stop'));
    await settleFiles(tester);

    await tester.tap(find.text('Back to list'));
    await settleFiles(tester);
    await tester.pumpAndSettle();

    expect(promptOnScreen(tester), isNull);
    expect(services.store.recordings, isEmpty);
    expect(services.scratch.clips.listSync(), isEmpty);
    expect(find.byIcon(Icons.check_circle), findsNothing);
  });

  testWidgets('a save that crosses a milestone celebrates, then opens the next phrase', (tester) async {
    useTallView(tester);
    await register(tester, speaker('spk-aaaaaa'));
    final ids = pack.prompts.map((prompt) => prompt.id).skip(1).take(9);
    for (final (index, id) in ids.indexed) {
      await addRecording(tester, recording('r$index', 'spk-aaaaaa').copyWith(promptId: id));
    }
    await tester.pumpWidget(app(PromptPickerScreen(speaker: speaker('spk-aaaaaa'), onChangeSpeaker: () {})));
    await tester.tap(find.text('Good morning'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Record'));
    await settleFiles(tester);
    await tester.tap(find.byTooltip('Stop'));
    await settleFiles(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settleUntil(tester, () => services.store.recordings.length == 10);
    await tester.pump(const Duration(milliseconds: 750));

    expect(find.text('You have recorded 10 items. Thank you!'), findsOneWidget);
    await tester.tap(find.text('Keep going'));
    await tester.pumpAndSettle();
    expect(promptOnScreen(tester), pack.prompts[10].id);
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
    await settleUntil(tester, () => services.store.recordings.isNotEmpty);

    final saved = services.store.recordings.single;
    expect(saved.promptId, 'need-ambulance');
    expect(saved.english, 'I need an ambulance');
    expect(saved.text, 'ꤊꤢ');
    expect(saved.textStatus, TextStatus.transcribed);
    expect(saved.mode, RecordingMode.phrase);
    expect(saved.durationSeconds, closeTo(1.5, 1e-9));
    expect(services.store.audioFile(saved.id).existsSync(), isTrue);
  });

  testWidgets('a joined phone uploads when the app starts and when it comes back to the front', (tester) async {
    link
      ..server = Uri.parse('https://rlp.example')
      ..status.value = LinkStatus.joined;
    await tester.pumpWidget(RlpApp(services: services));
    await settleUntil(tester, () => connections == 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settleUntil(tester, () => connections == 2);
  });

  testWidgets('the app starts on the home screen with its own theme', (tester) async {
    await tester.pumpWidget(RlpApp(services: services));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Phrasebook'), findsOneWidget);
  });

  List<String> filesUnder(Directory directory) => [
    for (final entry in directory.listSync(recursive: true))
      if (entry is File) entry.path.substring(directory.path.length + 1),
  ];

  Directory temporary() => services.scratch.temporary;

  NavigatorState navigator(WidgetTester tester) => tester.state<NavigatorState>(find.byType(Navigator));

  Future<void> openOverBlank(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(app(const SizedBox()));
    unawaited(navigator(tester).push(MaterialPageRoute<void>(builder: (_) => screen)));
    await tester.pumpAndSettle();
  }

  group('no voice is left behind', () {
    testWidgets('an export deletes its zip once shared, and withdrawal deletes the share sheet\'s copy', (
      tester,
    ) async {
      await register(tester, speaker('spk-aaaaaa'));
      await addRecording(tester, recording('r1', 'spk-aaaaaa'));
      await tester.pumpWidget(app(const ExportScreen()));

      await tester.tap(find.text('Export zip'));
      await settleUntil(
        tester,
        () => sharer.shared.isNotEmpty && filesUnder(temporary()).where((path) => path.endsWith('.zip')).length == 1,
      );

      expect(sharer.shared, hasLength(1));
      expect(filesUnder(temporary()).where((path) => path.endsWith('.zip')), [
        'share_plus/${File(sharer.shared.single).uri.pathSegments.last}',
      ]);

      await tester.runAsync(() => services.withdraw('spk-aaaaaa'));
      expect(filesUnder(temporary()).where((path) => path.endsWith('.zip')), isEmpty);
    });

    testWidgets('leaving while recording discards the clip', (tester) async {
      useTallView(tester);
      await register(tester, speaker('spk-aaaaaa'));
      await openOverBlank(
        tester,
        RecordClipScreen(
          speaker: speaker('spk-aaaaaa'),
          cue: const RecordCue(mode: RecordingMode.free),
          onChangeSpeaker: () {},
        ),
      );

      await tester.tap(find.byTooltip('Record'));
      await settleFiles(tester);
      expect(filesUnder(services.scratch.clips), hasLength(1));

      navigator(tester).pop();
      await tester.pumpAndSettle();
      await settleFiles(tester);

      expect(recorder.isRecording, isFalse);
      expect(filesUnder(services.scratch.clips), isEmpty);
    });

    testWidgets('leaving before the microphone has opened stops it and discards the clip', (tester) async {
      useTallView(tester);
      await register(tester, speaker('spk-aaaaaa'));
      await openOverBlank(
        tester,
        RecordClipScreen(
          speaker: speaker('spk-aaaaaa'),
          cue: const RecordCue(mode: RecordingMode.free),
          onChangeSpeaker: () {},
        ),
      );
      final gate = recorder.startGate = Completer<void>();

      await tester.tap(find.byTooltip('Record'));
      await settleFiles(tester);
      navigator(tester).pop();
      await tester.pumpAndSettle();
      await settleFiles(tester);
      gate.complete();
      await settleFiles(tester);

      expect(recorder.isRecording, isFalse);
      expect(filesUnder(services.scratch.clips), isEmpty);
    });

    testWidgets('leaving registration discards an unsaved consent clip', (tester) async {
      useTallView(tester);
      await openOverBlank(tester, const RegisterSpeakerScreen());

      await tester.tap(find.byTooltip('Record'));
      await settleFiles(tester);
      await tester.tap(find.byTooltip('Stop'));
      await settleFiles(tester);
      expect(filesUnder(services.scratch.clips), hasLength(1));

      navigator(tester).pop();
      await tester.pumpAndSettle();
      await settleFiles(tester);

      expect(filesUnder(services.scratch.clips), isEmpty);
      expect(services.store.speakers, isEmpty);
    });
  });

  testWidgets('export says the zip holds speakers who allowed training or sharing and every withdrawal, '
      'and is only for the data keeper', (tester) async {
    await tester.pumpWidget(app(const ExportScreen()));
    expect(
      find.text(
        'This zip holds the recordings of every speaker who allowed training or sharing and has not withdrawn, '
        'and the number of every speaker who has withdrawn. '
        'The recordings of phrasebook-only speakers stay on this phone. '
        'Give it only to the community\'s data keeper.',
      ),
      findsOneWidget,
    );
  });

  Future<void> recordConfirmation(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Record'));
    await settleFiles(tester);
    await tester.tap(find.byTooltip('Stop'));
    await settleFiles(tester);
  }

  testWidgets('registering needs a consent choice and the spoken confirmation', (tester) async {
    useTallView(tester);
    await tester.pumpWidget(app(const RegisterSpeakerScreen()));
    final save = find.widgetWithText(FilledButton, 'Save');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await recordConfirmation(tester);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tester.tap(find.text('Shared outside the project'));
    await tester.pump();
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
  });

  testWidgets('registering stays unsaveable without the spoken confirmation', (tester) async {
    useTallView(tester);
    await tester.pumpWidget(app(const RegisterSpeakerScreen()));
    await tester.tap(find.text('Used to train speech and translation tools'));
    await tester.pump();
    expect(find.text('Record the speaker saying they agree.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed, isNull);
  });

  testWidgets('registering stores a random id with the explanation version, then shows the number to keep', (
    tester,
  ) async {
    useTallView(tester);
    await openOverBlank(tester, const RegisterSpeakerScreen());
    final id = tester.widget<SelectableText>(find.byType(SelectableText)).data!;
    expect(RegExp(r'^spk-[0-9a-f]{6}$').hasMatch(id), isTrue);

    await tester.tap(find.text('Used to train speech and translation tools'));
    await tester.pump();
    await recordConfirmation(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settleUntil(tester, () => find.text('Keep this number').evaluate().isNotEmpty);
    await tester.pumpAndSettle();

    final stored = services.store.speaker(id)!;
    expect(stored.scopes, {ConsentScope.training});
    expect(stored.variety, 'unknown');
    expect(stored.hasConsentAudio, isTrue);
    expect(stored.consentVersion, pack.consentExplanation.version);
    expect(find.byType(RegisterSpeakerScreen, skipOffstage: false), findsOneWidget);
    expect(find.text(id), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await settleFiles(tester);
    await tester.pumpAndSettle();
    expect(find.text('Keep this number'), findsNothing);
    expect(find.byType(RegisterSpeakerScreen, skipOffstage: false), findsNothing);
  });

  group('the speaker and checker last chosen', () {
    Future<AppSettings> savedSettings(WidgetTester tester) async =>
        (await tester.runAsync(() => AppSettings.load(services.settingsFile)))!;

    Future<void> leaveAndReturn(WidgetTester tester, Widget screen) async {
      await tester.pageBack();
      await tester.pumpAndSettle();
      unawaited(navigator(tester).push(MaterialPageRoute<void>(builder: (_) => screen)));
      await tester.pumpAndSettle();
    }

    Finder chipFor(String id) => find.widgetWithText(ActionChip, id);

    testWidgets('start record with the speaker chosen, with their picture, and one tap returns to the picker', (
      tester,
    ) async {
      await register(tester, speaker('spk-aaaaaa'));
      await register(tester, speaker('spk-bbbbbb'));
      await openOverBlank(tester, const RecordStartScreen());
      await tester.tap(find.text('spk-aaaaaa'));
      await settleFiles(tester);

      await leaveAndReturn(tester, const RecordStartScreen());

      expect(find.text('What will they record?'), findsOneWidget);
      expect(chipFor('spk-aaaaaa'), findsOneWidget);
      expect(find.descendant(of: chipFor('spk-aaaaaa'), matching: find.byType(SpeakerBadge)), findsOneWidget);
      await tester.tap(chipFor('spk-aaaaaa'));
      await tester.pumpAndSettle();
      expect(find.text('Who is speaking?'), findsOneWidget);
    });

    testWidgets('start check with the checker chosen, with their picture, and one tap returns to the picker', (
      tester,
    ) async {
      await register(tester, speaker('spk-aaaaaa'));
      await register(tester, speaker('spk-bbbbbb'));
      await openOverBlank(tester, const ValidateStartScreen());
      await tester.tap(find.text('spk-bbbbbb'));
      await settleFiles(tester);

      await leaveAndReturn(tester, const ValidateStartScreen());

      expect(find.text('Who is checking?'), findsNothing);
      expect(chipFor('spk-bbbbbb'), findsOneWidget);
      expect(find.descendant(of: chipFor('spk-bbbbbb'), matching: find.byType(SpeakerBadge)), findsOneWidget);
      await tester.tap(chipFor('spk-bbbbbb'));
      await tester.pumpAndSettle();
      expect(find.text('Who is checking?'), findsOneWidget);
    });

    testWidgets('are kept apart: the checker is not the speaker offered in record', (tester) async {
      await register(tester, speaker('spk-aaaaaa'));
      await register(tester, speaker('spk-bbbbbb'));
      await tester.runAsync(() => services.rememberChecker('spk-bbbbbb'));

      await openOverBlank(tester, const RecordStartScreen());

      expect(find.text('Who is speaking?'), findsOneWidget);
    });

    testWidgets('a withdrawn speaker is chosen in neither record nor check, and is forgotten', (tester) async {
      await register(tester, speaker('spk-aaaaaa'));
      await tester.runAsync(() async {
        services.rememberRecorder('spk-aaaaaa');
        await services.rememberChecker('spk-aaaaaa');
        await services.store.withdraw('spk-aaaaaa');
      });

      await openOverBlank(tester, const RecordStartScreen());
      await settleFiles(tester);
      expect(find.text('Who is speaking?'), findsOneWidget);
      expect(services.rememberedRecorder, isNull);

      await openOverBlank(tester, const ValidateStartScreen());
      await settleFiles(tester);
      expect(find.text('Who is checking?'), findsOneWidget);
      expect((await savedSettings(tester)).checkers, isEmpty);
    });

    testWidgets('a checker mayCheck no longer allows is not chosen in check, and is forgotten', (tester) async {
      await register(tester, speaker('spk-aaaaaa', scopes: {ConsentScope.phrasebook}));
      await tester.runAsync(() async {
        services.rememberRecorder('spk-aaaaaa');
        await services.rememberChecker('spk-aaaaaa');
      });

      await openOverBlank(tester, const ValidateStartScreen());
      await settleFiles(tester);
      expect(find.text('Who is checking?'), findsOneWidget);
      expect((await savedSettings(tester)).checkers, isEmpty);

      await openOverBlank(tester, const RecordStartScreen());
      expect(chipFor('spk-aaaaaa'), findsOneWidget);
    });

    testWidgets('withdrawing from the speakers screen forgets the speaker at once', (tester) async {
      await register(tester, speaker('spk-0abc01'));
      await tester.runAsync(() async {
        services.rememberRecorder('spk-0abc01');
        await services.rememberChecker('spk-0abc01');
      });
      await tester.pumpWidget(app(const SpeakersScreen()));

      await tester.tap(find.byTooltip('Withdraw a speaker'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '0ABC01');
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Withdraw'));
      await tester.pump();
      await settleUntil(
        tester,
        () => tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.person_remove).first).onPressed != null,
      );

      expect(services.rememberedRecorder, isNull);
      expect((await savedSettings(tester)).checkers, isEmpty);
    });

    testWidgets('the clip screen shows the speaker large, and tapping them returns to the picker', (tester) async {
      useTallView(tester);
      await register(tester, speaker('spk-aaaaaa'));
      await register(tester, speaker('spk-bbbbbb'));
      await openOverBlank(tester, const RecordStartScreen());
      await tester.tap(find.text('spk-aaaaaa'));
      await settleFiles(tester);
      await tester.tap(find.text('Free speech'));
      await tester.pumpAndSettle();

      final change = find.byTooltip('Change speaker');
      final badge = find.descendant(of: change, matching: find.byType(SpeakerBadge));
      expect(tester.widget<SpeakerBadge>(badge).radius, greaterThanOrEqualTo(40));
      final number = tester.widget<Text>(find.descendant(of: change, matching: find.text('spk-aaaaaa')));
      expect(number.style!.fontSize, greaterThanOrEqualTo(28));

      await tester.tap(change);
      await tester.pumpAndSettle();
      expect(find.byType(RecordClipScreen), findsNothing);
      expect(find.text('Who is speaking?'), findsOneWidget);
    });

    testWidgets('changing speaker from a phrase leaves the phrase list too', (tester) async {
      useTallView(tester);
      await register(tester, speaker('spk-aaaaaa'));
      await openOverBlank(tester, const RecordStartScreen());
      await tester.tap(find.text('spk-aaaaaa'));
      await settleFiles(tester);
      await tester.tap(find.text('Say a phrase'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ListTile).first);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Change speaker'));
      await tester.pumpAndSettle();
      expect(find.byType(PromptPickerScreen), findsNothing);
      expect(find.text('Who is speaking?'), findsOneWidget);
    });

    group('after the app has been out of sight', () {
      var now = DateTime(2026, 12, 19, 10);

      Future<void> awayFor(WidgetTester tester, Duration away) async {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        now = now.add(away);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();
      }

      Future<void> start(WidgetTester tester) async {
        await register(tester, speaker('spk-aaaaaa'));
        await tester.runAsync(() async {
          services.rememberRecorder('spk-aaaaaa');
          await services.rememberChecker('spk-aaaaaa');
        });
        await tester.pumpWidget(RlpApp(services: services, now: () => now));
        await tester.pumpAndSettle();
      }

      testWidgets('for 30 minutes, record asks who is speaking, and check keeps its checker', (tester) async {
        await start(tester);

        await awayFor(tester, const Duration(minutes: 30));

        expect(services.rememberedRecorder, isNull);
        expect(services.rememberedChecker?.id, 'spk-aaaaaa');
        await tester.tap(find.text('Record'));
        await tester.pumpAndSettle();
        expect(find.text('Who is speaking?'), findsOneWidget);
      });

      testWidgets('for 30 minutes while recording, the app comes back asking who is speaking', (tester) async {
        useTallView(tester);
        await start(tester);
        await tester.tap(find.text('Record'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Free speech'));
        await tester.pumpAndSettle();

        await awayFor(tester, const Duration(minutes: 30));

        expect(find.byType(RecordClipScreen), findsNothing);
        expect(find.text('Who is speaking?'), findsOneWidget);
      });

      testWidgets('for less, record keeps the speaker', (tester) async {
        await start(tester);

        await awayFor(tester, const Duration(minutes: 29));

        expect(services.rememberedRecorder?.id, 'spk-aaaaaa');
        await tester.tap(find.text('Record'));
        await tester.pumpAndSettle();
        expect(find.text('What will they record?'), findsOneWidget);
      });

      testWidgets('the settings hold no time or date', (tester) async {
        await start(tester);

        await awayFor(tester, const Duration(minutes: 29));
        await awayFor(tester, const Duration(hours: 2));

        final text = (await tester.runAsync(() => services.settingsFile.readAsString()))!;
        final json = jsonDecode(text) as Map<String, dynamic>;
        expect(json.keys, unorderedEquals(['pack', 'script', 'region', 'update_on_mobile_data', 'checkers']));
        expect(text, isNot(contains(RegExp(r'\d{4}-\d{2}|\d{2}:\d{2}|20\d{8}'))));
      });
    });
  });

  testWidgets('a speaker registered from recording becomes the one being recorded', (tester) async {
    useTallView(tester);
    await openOverBlank(tester, const RecordStartScreen());
    await tester.tap(find.text('New speaker'));
    await tester.pumpAndSettle();
    final id = tester.widget<SelectableText>(find.byType(SelectableText)).data!;
    await tester.tap(find.text('Played to others in the phrasebook'));
    await tester.pump();
    await recordConfirmation(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settleUntil(tester, () => find.text('Keep this number').evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await settleFiles(tester);
    await tester.pumpAndSettle();

    expect(find.text('What will they record?'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, id), findsOneWidget);
  });

  testWidgets('a withdrawn speaker is offered neither for recording nor for checking', (tester) async {
    await register(tester, speaker('spk-aaaaaa'));
    await register(tester, speaker('spk-bbbbbb'));
    await tester.runAsync(() => services.store.withdraw('spk-aaaaaa'));

    await tester.pumpWidget(app(const RecordStartScreen()));
    expect(find.text('spk-aaaaaa'), findsNothing);
    expect(find.text('spk-bbbbbb'), findsOneWidget);

    await tester.pumpWidget(app(const ValidateStartScreen()));
    expect(find.text('spk-aaaaaa'), findsNothing);
    expect(find.text('spk-bbbbbb'), findsOneWidget);
  });

  testWidgets('a speaker registered from checking who allowed only the phrasebook is not made the checker', (
    tester,
  ) async {
    useTallView(tester);
    await openOverBlank(tester, const ValidateStartScreen());
    await tester.tap(find.text('New speaker'));
    await tester.pumpAndSettle();
    final id = tester.widget<SelectableText>(find.byType(SelectableText)).data!;
    await tester.tap(find.text('Played to others in the phrasebook'));
    await tester.pump();
    await recordConfirmation(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settleUntil(tester, () => find.text('Keep this number').evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await settleFiles(tester);
    await tester.pumpAndSettle();

    expect(services.store.speaker(id), isNotNull);
    expect(find.text('Who is checking?'), findsOneWidget);
    expect(find.text(id), findsNothing);
  });

  testWidgets('registration gives the full address the explanation came from', (tester) async {
    useTallView(tester);
    await tester.pumpWidget(app(const RegisterSpeakerScreen()));
    expect(find.text('From https://packs.example/karenni/pack.json'), findsOneWidget);
  });

  testWidgets('the spoken explanation plays from the pack\'s own file', (tester) async {
    useTallView(tester);
    useEditedPack(useAgreedExplanation);
    final player = PathPlayer();
    services = AppServices(
      packs: services.packs,
      installed: services.installed,
      installer: installer,
      store: services.store,
      ledger: services.ledger,
      pictures: services.pictures,
      models: services.models,
      scratch: services.scratch,
      settingsFile: services.settingsFile,
      settings: const AppSettings(),
      link: link,
      recorder: recorder,
      player: player,
    );
    await tester.pumpWidget(app(const RegisterSpeakerScreen()));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Eastern Kayah'));
    await tester.pump();
    await tester.tap(find.byTooltip('Play'));
    await tester.pump();

    expect(player.played, ['${karenniDirectory.path}/consent/eky.wav']);
  });

  testWidgets('registration shows the explanation, with a banner while it is a placeholder', (tester) async {
    useTallView(tester);
    await tester.pumpWidget(app(const RegisterSpeakerScreen()));
    expect(find.text(pack.consentExplanation.english), findsOneWidget);
    expect(find.text('Placeholder explanation: not for real use'), findsOneWidget);
    expect(find.byTooltip('Play'), findsNothing);
    expect(find.textContaining('paper'), findsNothing);
  });

  group('a placeholder explanation', () {
    const registrationOff = 'Registration is off until the community agrees the explanation.';

    Future<FilledButton> completeForm(WidgetTester tester, {required bool debug}) async {
      useTallView(tester);
      await tester.pumpWidget(app(RegisterSpeakerScreen(debug: debug)));
      await tester.tap(find.text('Used to train speech and translation tools'));
      await tester.pump();
      await recordConfirmation(tester);
      return tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'));
    }

    test('is a debug build only when Flutter says so', () {
      expect(const RegisterSpeakerScreen().debug, kDebugMode);
    });

    testWidgets('keeps Save disabled outside a debug build, saying why', (tester) async {
      expect((await completeForm(tester, debug: false)).onPressed, isNull);
      expect(find.text('Placeholder explanation: not for real use'), findsOneWidget);
      expect(find.text(registrationOff), findsOneWidget);
    });

    testWidgets('still allows Save in a debug build', (tester) async {
      expect((await completeForm(tester, debug: true)).onPressed, isNotNull);
      expect(find.text('Placeholder explanation: not for real use'), findsOneWidget);
      expect(find.text(registrationOff), findsNothing);
    });

    testWidgets('once agreed, allows Save outside a debug build', (tester) async {
      useEditedPack((json) {
        useAgreedExplanation(json);
      });
      expect((await completeForm(tester, debug: false)).onPressed, isNotNull);
      expect(find.text(registrationOff), findsNothing);
    });
  });

  testWidgets('registration shows the explanation in the speaker\'s language and offers to play it', (tester) async {
    useTallView(tester);
    useEditedPack(useAgreedExplanation);
    await tester.pumpWidget(app(const RegisterSpeakerScreen()));
    expect(find.text('Placeholder explanation: not for real use'), findsNothing);
    expect(find.text('A made-up explanation in English.'), findsOneWidget);
    expect(find.byTooltip('Play'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Eastern Kayah'));
    await tester.pump();
    expect(find.text('Made-up explanation for eky'), findsOneWidget);
    expect(find.text('A made-up explanation in English.'), findsNothing);
    expect(find.byTooltip('Play'), findsOneWidget);
  });

  testWidgets('a failed recording save says so and lets the user try again', (tester) async {
    useTallView(tester);
    await register(tester, speaker('spk-aaaaaa'));
    await tester.pumpWidget(
      app(
        RecordClipScreen(
          speaker: speaker('spk-aaaaaa'),
          cue: const RecordCue(mode: RecordingMode.free),
          onChangeSpeaker: () {},
        ),
      ),
    );
    await tester.tap(find.byTooltip('Record'));
    await settleFiles(tester);
    await tester.tap(find.byTooltip('Stop'));
    await settleFiles(tester);
    await tester.runAsync(() => services.withdraw('spk-aaaaaa'));

    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settleUntil(tester, () => find.textContaining('Could not save').evaluate().isNotEmpty);

    expect(find.textContaining('Could not save'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed, isNotNull);
    expect(services.store.recordings, isEmpty);
  });

  testWidgets('a failed registration says so and lets the user try again', (tester) async {
    useTallView(tester);
    await tester.pumpWidget(app(const RegisterSpeakerScreen()));
    final id = tester.widget<SelectableText>(find.byType(SelectableText)).data!;
    await register(tester, speaker(id));

    await tester.tap(find.text('Used to train speech and translation tools'));
    await tester.pump();
    await recordConfirmation(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settleFiles(tester);

    expect(find.textContaining('Could not save'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed, isNotNull);
  });

  testWidgets('settings allow language updates on mobile data, and keep the choice', (tester) async {
    useTallView(tester);
    await tester.pumpWidget(app(const SettingsScreen()));
    final toggle = find.widgetWithText(SwitchListTile, 'Download language updates on mobile data');
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);

    await tester.runAsync(() async {
      tester.widget<SwitchListTile>(toggle).onChanged!(true);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();

    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    expect(services.updateOnMobileData, isTrue);
    expect((await tester.runAsync(() => AppSettings.load(services.settingsFile)))!.updateOnMobileData, isTrue);
  });

  testWidgets('settings with one language offer to add another', (tester) async {
    useTallView(tester);
    await tester.pumpWidget(app(const SettingsScreen()));

    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Karenni'), findsOneWidget);
    await tester.tap(find.text('Add a language'));
    await tester.pumpAndSettle();

    expect(find.byType(AddLanguageScreen), findsOneWidget);
  });

  testWidgets('a language added from settings is switched to, and settings close', (tester) async {
    useTallView(tester);
    final requested = <String>[];
    await tester.pumpWidget(app(const HomeScreen(), switchPack: (id) async => requested.add(id)));
    await openVolunteerTool(tester, 'Settings');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a language'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'https://packs.example/second/pack.json');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(installer.requested, [Uri.parse('https://packs.example/second/pack.json')]);
    expect(requested, ['karenni']);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(SettingsScreen), findsNothing);
  });

  testWidgets('a join code from settings for the open language joins its own link and leaves it working', (
    tester,
  ) async {
    useTallView(tester);
    await tester.pumpWidget(app(const HomeScreen(), switchPack: (id) async {}));
    await openVolunteerTool(tester, 'Settings');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a language'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField),
      '{"rlp":1,"url":"https://rlp.example","code":"ABCDEFGHIJKLMNOPQRSTUVWXYZ"}',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await tester.pumpAndSettle();

    expect(link.joined.single.server, Uri.parse('https://rlp.example'));
    expect(link.disposed, isFalse);
  });

  group('a copy that no longer opens, added again from settings,', () {
    Future<void> paste(WidgetTester tester, String text, {SecretStore? secrets}) async {
      useTallView(tester);
      await tester.pumpWidget(app(const HomeScreen(), secrets: secrets));
      await openVolunteerTool(tester, 'Settings');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a language'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
    }

    testWidgets('is offered to be replaced from the server another language has joined', (tester) async {
      final secrets = MemorySecretStore()
        ..values['backend_server.other'] = 'https://other.example'
        ..values['backend_token.other'] = 'rlpd_${'a' * 43}';
      installer.error = PackInstalledElsewhereException(
        LanguagePack.parse(karenniJson().replaceFirst('"karenni"', '"other"').replaceFirst('"Karenni"', '"Other"')),
      );
      await paste(tester, 'https://other.example/v1/pack/pack.json', secrets: secrets);

      expect(find.text('Replace Other?'), findsOneWidget);
    });

    testWidgets('is offered to be replaced from the server the open language has joined', (tester) async {
      link.status.value = LinkStatus.joined;
      link.server = Uri.parse('https://rlp.example');
      installer.error = PackInstalledElsewhereException(karenniPack());
      await paste(tester, 'https://rlp.example/v1/pack/pack.json');

      expect(find.text('Replace Karenni?'), findsOneWidget);
    });

    testWidgets('is refused from the server that revoked this phone', (tester) async {
      link
        ..server = Uri.parse('https://rlp.example')
        ..status.value = LinkStatus.revoked;
      installer.error = PackInstalledElsewhereException(karenniPack());
      await paste(tester, 'https://rlp.example/v1/pack/pack.json');

      expect(find.text('Replace Karenni?'), findsNothing);
    });

    testWidgets('is refused from the server when its language has joined none', (tester) async {
      installer.error = PackInstalledElsewhereException(karenniPack());
      await paste(tester, 'https://rlp.example/v1/pack/pack.json');

      expect(find.text('Replace Karenni?'), findsNothing);
      expect(find.text('Karenni on this phone no longer opens, and this address cannot replace it.'), findsOneWidget);
    });
  });

  testWidgets('a language that fails to open is reported and settings stay open', (tester) async {
    final other = LanguagePack.parse(
      karenniJson().replaceFirst('"karenni"', '"other"').replaceFirst('"Karenni"', '"Second pack"'),
    );
    services = AppServices(
      packs: [pack, other],
      installed: installed,
      installer: installer,
      store: services.store,
      ledger: services.ledger,
      pictures: services.pictures,
      models: services.models,
      scratch: services.scratch,
      settingsFile: services.settingsFile,
      settings: const AppSettings(),
      link: link,
      recorder: recorder,
    );
    final requested = <String>[];
    await tester.pumpWidget(
      app(
        const SettingsScreen(),
        switchPack: (id) async {
          requested.add(id);
          throw const FileSystemException('disk full');
        },
      ),
    );

    tester.widget<DropdownMenu<String>>(find.byType(DropdownMenu<String>).first).onSelected!('other');
    await tester.pumpAndSettle();

    expect(requested, ['other']);
    expect(find.textContaining('disk full'), findsOneWidget);
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('settings offer to remove a partial model download', (tester) async {
    useTallView(tester);
    final model = pack.asrModels.single;
    await tester.runAsync(() async {
      final directory = await services.models.directoryFor(model).create(recursive: true);
      await File('${directory.path}/${model.files.first.name}.part').writeAsString('partial');
    });
    await tester.pumpWidget(app(const SettingsScreen()));

    await tester.tap(find.text('Remove partial download'));
    await settleUntil(tester, () => find.text('Remove partial download').evaluate().isEmpty);

    expect(services.models.hasPartialFiles(model), isFalse);
  });

  group('Server', () {
    const code = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    const joinText = '{"rlp":1,"url":"https://rlp.example","code":"$code"}';

    Future<void> openSettings(WidgetTester tester) async {
      useTallView(tester);
      await tester.pumpWidget(app(const SettingsScreen()));
    }

    Future<void> paste(WidgetTester tester, String text) async {
      await tester.tap(find.text('Paste code'));
      await tester.pumpAndSettle();
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), text);
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();
    }

    Future<void> pasteAndConfirm(WidgetTester tester, String text) async {
      await paste(tester, text);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Join')));
      await tester.pumpAndSettle();
    }

    testWidgets('a phone that has not joined offers to scan or paste a code', (tester) async {
      await openSettings(tester);
      expect(find.text('Not joined: nothing is uploaded.'), findsOneWidget);
      expect(find.text('Scan code'), findsOneWidget);
      expect(find.text('Paste code'), findsOneWidget);
      expect(find.text('Leave'), findsNothing);
    });

    testWidgets('a pasted code joins the server it names', (tester) async {
      await openSettings(tester);
      await pasteAndConfirm(tester, joinText);

      expect(link.joined, [JoinCode(server: Uri.parse('https://rlp.example'), code: code)]);
      expect(find.text('Joined rlp.example'), findsOneWidget);
      expect(find.text('Leave'), findsOneWidget);
      expect(find.text('Paste code'), findsNothing);
    });

    testWidgets('a code names its server and joins only once confirmed', (tester) async {
      await openSettings(tester);
      await paste(tester, joinText);

      expect(find.text('Join rlp.example?'), findsOneWidget);
      expect(link.joined, isEmpty);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(link.joined, isEmpty);
      expect(find.text('Not joined: nothing is uploaded.'), findsOneWidget);
    });

    testWidgets('text that is not a join code is refused before reaching the server', (tester) async {
      await openSettings(tester);
      await paste(tester, 'https://rlp.example');

      expect(find.text('This is not a join code.'), findsOneWidget);
      expect(link.joined, isEmpty);
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('a code the server refuses says to ask for a new one', (tester) async {
      link.joinError = JoinRefusedException();
      await openSettings(tester);
      await pasteAndConfirm(tester, joinText);

      expect(find.textContaining('ask for a new one'), findsOneWidget);
      expect(find.text('Not joined: nothing is uploaded.'), findsOneWidget);
    });

    testWidgets('a server that cannot be reached says so', (tester) async {
      link.joinError = const SocketException('Connection refused');
      await openSettings(tester);
      await pasteAndConfirm(tester, joinText);

      expect(find.textContaining('Could not reach the server'), findsOneWidget);
    });

    testWidgets('a server publishing another language is not joined, naming both languages', (tester) async {
      installer.publishedPack = (id: 'other', name: 'Other Language');
      await openSettings(tester);
      await pasteAndConfirm(tester, joinText);

      expect(installer.asked, [Uri.parse('https://rlp.example/v1/pack/pack.json')]);
      expect(link.joined, isEmpty);
      final message = find.descendant(of: find.byType(SnackBar), matching: find.byType(Text));
      expect(tester.widget<Text>(message).data, allOf(contains('Other Language'), contains('Karenni')));
      expect(find.text('Not joined: nothing is uploaded.'), findsOneWidget);
    });

    testWidgets('a server publishing this language is joined', (tester) async {
      installer.publishedPack = (id: 'karenni', name: 'Karenni');
      await openSettings(tester);
      await pasteAndConfirm(tester, joinText);

      expect(link.joined, hasLength(1));
    });

    testWidgets('a server that cannot be asked its language is not joined, and says it cannot be reached', (
      tester,
    ) async {
      for (final error in [
        const SocketException('Connection refused'),
        TimeoutException('silent'),
        PackUnavailableException(500),
      ]) {
        installer.publishedError = error;
        await openSettings(tester);
        await pasteAndConfirm(tester, joinText);

        expect(find.textContaining('Could not reach the server'), findsOneWidget, reason: '$error');
        expect(link.joined, isEmpty);
        ScaffoldMessenger.of(tester.element(find.byType(SettingsScreen))).removeCurrentSnackBar();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('a server answer that is not understood says so', (tester) async {
      link.joinError = const FormatException('Malformed device token');
      await openSettings(tester);
      await pasteAndConfirm(tester, joinText);

      expect(find.textContaining('not understood'), findsOneWidget);
    });

    testWidgets('leaving asks first, then leaves', (tester) async {
      link
        ..server = Uri.parse('https://rlp.example')
        ..status.value = LinkStatus.joined;
      await openSettings(tester);

      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(find.textContaining('rejoin code'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(link.left, 0);

      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Leave')));
      await tester.pumpAndSettle();

      expect(link.left, 1);
      expect(find.text('Not joined: nothing is uploaded.'), findsOneWidget);
      expect(find.textContaining('revoke'), findsNothing);
    });

    testWidgets('leaving a server that cannot be reached asks for the operator to revoke the phone', (tester) async {
      link
        ..server = Uri.parse('https://rlp.example')
        ..status.value = LinkStatus.joined
        ..reachable = false;
      await openSettings(tester);

      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Leave')));
      await tester.pumpAndSettle();

      expect(find.textContaining('revoke this phone'), findsOneWidget);
    });

    testWidgets('a revoked phone says so and offers to join again', (tester) async {
      link
        ..server = Uri.parse('https://rlp.example')
        ..status.value = LinkStatus.revoked;
      await openSettings(tester);

      expect(find.textContaining('rlp.example revoked this phone'), findsOneWidget);
      expect(find.textContaining('rejoin code'), findsOneWidget);
      expect(find.text('Paste code'), findsOneWidget);
      expect(find.text('Scan code'), findsOneWidget);
    });
  });

  group('Uploads', () {
    Future<void> collect(WidgetTester tester) async {
      await register(tester, speaker('spk-aaaaaa'));
      await addRecording(tester, recording('r1', 'spk-aaaaaa'));
      await addRecording(
        tester,
        recording('r2', 'spk-aaaaaa').copyWith(mode: RecordingMode.free, english: null, promptId: null),
      );
      await addRecording(tester, recording('r3', 'spk-aaaaaa').copyWith(english: 'Where is the bus stop?'));
      await tester.runAsync(() async {
        final [r1, r2, r3] = services.store.recordings;
        await services.ledger.acknowledge(RecordingUpload(r1));
        await services.ledger.acknowledge(RecordingAudioUpload(r1));
        await services.ledger.acknowledge(RecordingUpload(r2));
        await services.ledger.refuse(RecordingUpload(r3), 'owned_elsewhere');
      });
    }

    void join() => link
      ..server = Uri.parse('https://rlp.example')
      ..status.value = LinkStatus.joined;

    testWidgets('home shows no upload status when the language has not joined a server', (tester) async {
      await collect(tester);
      await tester.pumpWidget(app(const HomeScreen()));

      expect(find.byKey(const ValueKey('upload-status')), findsNothing);
    });

    String uploadStatus(WidgetTester tester) => tester
        .widgetList<Text>(find.descendant(of: find.byKey(const ValueKey('upload-status')), matching: find.byType(Text)))
        .single
        .data!;

    testWidgets('home says all is sent once the server holds every recording that may upload', (tester) async {
      join();
      await register(tester, speaker('spk-aaaaaa'));
      await register(tester, speaker('spk-bbbbbb', scopes: {ConsentScope.phrasebook}));
      await addRecording(tester, recording('r1', 'spk-aaaaaa'));
      await addRecording(tester, recording('r2', 'spk-bbbbbb'));
      await tester.runAsync(() async {
        final r1 = services.store.recordings.first;
        await services.ledger.acknowledge(RecordingUpload(r1));
        await services.ledger.acknowledge(RecordingAudioUpload(r1));
      });
      await tester.pumpWidget(app(const HomeScreen()));

      expect(uploadStatus(tester), 'All sent');
    });

    testWidgets('home counts the recordings waiting, and follows the ledger', (tester) async {
      join();
      await register(tester, speaker('spk-aaaaaa'));
      await addRecording(tester, recording('r1', 'spk-aaaaaa'));
      await addRecording(tester, recording('r2', 'spk-aaaaaa'));
      await tester.pumpWidget(app(const HomeScreen()));
      expect(uploadStatus(tester), '2 waiting to upload');

      await tester.runAsync(() async {
        final r1 = services.store.recordings.first;
        await services.ledger.acknowledge(RecordingUpload(r1));
        await services.ledger.acknowledge(RecordingAudioUpload(r1));
      });
      await tester.pump();
      expect(uploadStatus(tester), '1 waiting to upload');
    });

    testWidgets('home shows a refused recording as a problem', (tester) async {
      join();
      await collect(tester);
      await tester.pumpWidget(app(const HomeScreen()));

      expect(uploadStatus(tester), '1 refused by the server');
    });

    testWidgets('home shows a revoked server link as a problem', (tester) async {
      link
        ..server = Uri.parse('https://rlp.example')
        ..status.value = LinkStatus.revoked;
      await tester.pumpWidget(app(const HomeScreen()));

      expect(uploadStatus(tester), 'The server stopped this phone uploading');
    });

    testWidgets('home\'s upload status opens uploads', (tester) async {
      useTallView(tester);
      join();
      await tester.pumpWidget(app(const HomeScreen()));
      await tester.tap(find.byKey(const ValueKey('upload-status')));
      await tester.pumpAndSettle();
      expect(find.byType(UploadsScreen), findsOneWidget);
    });

    testWidgets('counts each status and lists recordings by prompt or mode, with the reason for a refusal', (
      tester,
    ) async {
      useTallView(tester);
      join();
      await collect(tester);
      await tester.pumpWidget(app(const UploadsScreen()));

      expect(find.text('1 waiting'), findsOneWidget);
      expect(find.text('1 uploaded'), findsOneWidget);
      expect(find.text('1 refused'), findsOneWidget);

      ListTile tile(String title) => tester.widget<ListTile>(find.widgetWithText(ListTile, title));
      expect((tile('I need to see a doctor').leading as Icon).icon, Icons.cloud_done);
      expect((tile('Free speech').leading as Icon).icon, Icons.schedule);
      expect((tile('Where is the bus stop?').leading as Icon).icon, Icons.block);
      expect(find.text('spk-aaaaaa'), findsNWidgets(2));
      expect(find.text('spk-aaaaaa · Another phone sent this speaker first.'), findsOneWidget);
    });

    testWidgets('a phrasebook-only speaker\'s recordings are counted and shown as staying on this phone', (
      tester,
    ) async {
      useTallView(tester);
      join();
      await collect(tester);
      await register(tester, speaker('spk-bbbbbb', scopes: {ConsentScope.phrasebook}));
      await addRecording(tester, recording('r4', 'spk-bbbbbb').copyWith(english: 'Thank you'));
      await tester.pumpWidget(app(const UploadsScreen()));

      expect(find.text('1 waiting'), findsOneWidget);
      expect(find.text('1 stays on this phone'), findsOneWidget);
      final tile = tester.widget<ListTile>(find.widgetWithText(ListTile, 'Thank you'));
      expect((tile.leading as Icon).icon, Icons.phone_android);
      expect(find.text('spk-bbbbbb · Phrasebook only, so it stays on this phone.'), findsOneWidget);
    });

    testWidgets('follows uploads as the server acknowledges them', (tester) async {
      join();
      await collect(tester);
      await tester.pumpWidget(app(const UploadsScreen()));

      await tester.runAsync(() => services.ledger.acknowledge(RecordingAudioUpload(services.store.recordings[1])));
      await tester.pump();
      expect(find.text('0 waiting'), findsOneWidget);
      expect(find.text('2 uploaded'), findsOneWidget);
    });

    testWidgets('upload now sends what is waiting', (tester) async {
      join();
      await tester.pumpWidget(app(const UploadsScreen()));
      expect(find.text('Joined rlp.example'), findsOneWidget);

      await tester.tap(find.text('Upload now'));
      await settleUntil(tester, () => connections == 1);
    });

    testWidgets('a phone that has not joined uploads nothing and says so', (tester) async {
      await collect(tester);
      await tester.pumpWidget(app(const UploadsScreen()));

      expect(find.text('Not joined: nothing is uploaded.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Upload now')).onPressed, isNull);
    });

    testWidgets('a revoked phone says so', (tester) async {
      link
        ..server = Uri.parse('https://rlp.example')
        ..status.value = LinkStatus.revoked;
      await tester.pumpWidget(app(const UploadsScreen()));

      expect(find.textContaining('rlp.example revoked this phone'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Upload now')).onPressed, isNull);
    });

    testWidgets('an empty collection says there is nothing to upload', (tester) async {
      await tester.pumpWidget(app(const UploadsScreen()));
      expect(find.text('Nothing recorded yet.'), findsOneWidget);
    });
  });

  group('Speaker pictures', () {
    const bird = (picture: SpeakerPicture.bird, colour: SpeakerColour.darkBlue);
    const fish = (picture: SpeakerPicture.fish, colour: SpeakerColour.orange);

    Future<void> twoSpeakers(WidgetTester tester) async {
      await register(tester, speaker('spk-aaaaaa'));
      await register(tester, speaker('spk-bbbbbb'));
      await tester.runAsync(() async {
        await services.pictures.choose('spk-aaaaaa', bird);
        await services.pictures.choose('spk-bbbbbb', fish);
      });
    }

    Finder badge(String label) =>
        find.descendant(of: find.byType(SpeakerBadge), matching: find.bySemanticsLabel(label));

    testWidgets('a badge reads as its picture and colour', (tester) async {
      final semantics = tester.ensureSemantics();
      await twoSpeakers(tester);
      await tester.pumpWidget(app(const SpeakersScreen()));

      final badges = find.byWidgetPredicate((widget) => widget is SpeakerBadge && widget.speakerId == 'spk-aaaaaa');
      expect(tester.getSemantics(badges), matchesSemantics(label: 'Bird, Dark blue', isImage: true));
      semantics.dispose();
    });

    testWidgets('the speaker picker shows each speaker\'s picture beside their number', (tester) async {
      final semantics = tester.ensureSemantics();
      await twoSpeakers(tester);
      await tester.pumpWidget(app(const RecordStartScreen()));

      expect(badge('Bird, Dark blue'), findsOneWidget);
      expect(badge('Fish, Orange'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the record screens show the speaker\'s picture beside their number', (tester) async {
      useTallView(tester);
      final semantics = tester.ensureSemantics();
      await twoSpeakers(tester);
      await tester.pumpWidget(app(const RecordStartScreen()));
      await tester.tap(find.text('spk-aaaaaa'));
      await tester.pumpAndSettle();
      expect(badge('Bird, Dark blue'), findsOneWidget);
      expect(badge('Fish, Orange'), findsNothing);

      await tester.tap(find.text('Free speech'));
      await tester.pumpAndSettle();
      expect(find.byType(RecordClipScreen), findsOneWidget);
      expect(find.descendant(of: find.byTooltip('Change speaker'), matching: badge('Bird, Dark blue')), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('checking shows the checker\'s picture beside their number', (tester) async {
      final semantics = tester.ensureSemantics();
      await twoSpeakers(tester);
      await addRecording(tester, recording('r1', 'spk-aaaaaa', text: 'ꤊꤢ'));
      await tester.pumpWidget(app(const ValidateStartScreen()));
      await tester.tap(find.text('spk-bbbbbb'));
      await tester.pumpAndSettle();

      expect(find.descendant(of: find.byType(AppBar), matching: badge('Fish, Orange')), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the speakers screen shows each current speaker\'s picture, and none for a withdrawn one', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await twoSpeakers(tester);
      await register(tester, speaker('spk-cccccc'));
      await tester.runAsync(() => services.withdraw('spk-bbbbbb'));
      await tester.pumpWidget(app(const SpeakersScreen()));

      expect(badge('Bird, Dark blue'), findsOneWidget);
      expect(badge('Fish, Orange'), findsNothing);
      final derived = derivedChoice('spk-cccccc');
      final label = '${derived.picture.name[0].toUpperCase()}${derived.picture.name.substring(1)}';
      expect(find.bySemanticsLabel(RegExp('^$label, ')), findsOneWidget, reason: 'a speaker without a choice');
      expect(find.byType(SpeakerBadge), findsNWidgets(2));
      semantics.dispose();
    });

    testWidgets('uploads name each joined language whose recordings cannot be read', (tester) async {
      await tester.pumpWidget(app(const UploadsScreen(), unreadablePacks: ['karenni']));

      expect(find.textContaining('Karenni: its recordings on this phone cannot be read'), findsOneWidget);
    });

    testWidgets('uploads name no language when every one can be read', (tester) async {
      await tester.pumpWidget(app(const UploadsScreen()));

      expect(find.textContaining('cannot be read'), findsNothing);
    });

    testWidgets('uploads show each recording\'s speaker picture beside their number', (tester) async {
      final semantics = tester.ensureSemantics();
      await twoSpeakers(tester);
      await addRecording(tester, recording('r1', 'spk-aaaaaa'));
      await addRecording(tester, recording('r2', 'spk-bbbbbb'));
      await tester.pumpWidget(app(const UploadsScreen()));

      expect(badge('Bird, Dark blue'), findsOneWidget);
      expect(badge('Fish, Orange'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('registration offers only pictures no other speaker on this phone holds, and keeps the choice', (
      tester,
    ) async {
      useTallView(tester);
      await twoSpeakers(tester);
      await openOverBlank(tester, const RegisterSpeakerScreen());
      final id = tester.widget<SelectableText>(find.byType(SelectableText)).data!;
      await tester.tap(find.text('Used to train speech and translation tools'));
      await tester.pump();
      await recordConfirmation(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settleUntil(tester, () => find.text('Keep this number').evaluate().isNotEmpty);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Dark blue'));
      await settleFiles(tester);
      expect(find.byTooltip('Bird'), findsNothing);
      expect(find.byTooltip('Rabbit'), findsOneWidget);
      await tester.tap(find.byTooltip('Orange'));
      await settleFiles(tester);
      expect(find.byTooltip('Fish'), findsNothing);
      await tester.tap(find.byTooltip('Rabbit'));
      await settleFiles(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await settleFiles(tester);
      await tester.pumpAndSettle();
      expect(find.byType(RegisterSpeakerScreen, skipOffstage: false), findsNothing);
      expect(services.pictures.chosen[id], (picture: SpeakerPicture.rabbit, colour: SpeakerColour.orange));
    });

    testWidgets('registration keeps the picture shown when none is chosen', (tester) async {
      useTallView(tester);
      await openOverBlank(tester, const RegisterSpeakerScreen());
      final id = tester.widget<SelectableText>(find.byType(SelectableText)).data!;
      await tester.tap(find.text('Used to train speech and translation tools'));
      await tester.pump();
      await recordConfirmation(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settleUntil(tester, () => find.text('Keep this number').evaluate().isNotEmpty);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await settleFiles(tester);
      await tester.pumpAndSettle();
      expect(find.byType(RegisterSpeakerScreen, skipOffstage: false), findsNothing);
      expect(services.pictures.chosen[id], derivedChoice(id));
    });

    testWidgets('registration keeps the picture shown when the number screen is left by going back', (tester) async {
      useTallView(tester);
      await openOverBlank(tester, const RegisterSpeakerScreen());
      final id = tester.widget<SelectableText>(find.byType(SelectableText)).data!;
      await tester.tap(find.text('Used to train speech and translation tools'));
      await tester.pump();
      await recordConfirmation(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settleUntil(tester, () => find.text('Keep this number').evaluate().isNotEmpty);
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await settleFiles(tester);
      await tester.pumpAndSettle();
      expect(find.byType(RegisterSpeakerScreen, skipOffstage: false), findsNothing);
      expect(services.pictures.chosen[id], derivedChoice(id));
    });

    testWidgets('tapping a speaker\'s picture changes it, offering only free pictures, and the change is kept', (
      tester,
    ) async {
      useTallView(tester);
      final semantics = tester.ensureSemantics();
      await twoSpeakers(tester);
      await tester.pumpWidget(app(const SpeakersScreen()));

      await tester.tap(find.ancestor(of: badge('Bird, Dark blue'), matching: find.byTooltip('Change picture')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Orange'));
      await settleFiles(tester);
      expect(find.byTooltip('Fish'), findsNothing);
      await tester.tap(find.byTooltip('Rooster'));
      await settleFiles(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();

      const rooster = (picture: SpeakerPicture.rooster, colour: SpeakerColour.orange);
      const changed = 'spk-aaaaaa';
      expect(services.pictures.chosen[changed], rooster);
      expect(badge('Rooster, Orange'), findsOneWidget);
      final reopened = await tester.runAsync(
        () => SpeakerPictureStore.open(File('${root.path}/collection/pictures.json'), speakers: {changed}),
      );
      expect(reopened!.chosen[changed], rooster);
      semantics.dispose();
    });
  });

  group('Playing', () {
    late HeldPlayer player;

    setUp(() {
      player = HeldPlayer();
      services = AppServices(
        packs: services.packs,
        installed: services.installed,
        installer: installer,
        store: services.store,
        ledger: services.ledger,
        pictures: services.pictures,
        models: services.models,
        scratch: services.scratch,
        settingsFile: services.settingsFile,
        settings: const AppSettings(),
        link: link,
        recorder: recorder,
        player: player,
      );
    });

    String audioOf(String id) => services.store.audioFile(id).path;

    Future<void> judge(WidgetTester tester, String verdict) async {
      final judged = services.store.validations.length + 1;
      await tester.runAsync(() => tester.tap(find.widgetWithText(FilledButton, verdict)));
      await settleUntil(tester, () => services.store.validations.length == judged);
      await tester.pump();
      await tester.pump();
    }

    Future<void> openCheck(WidgetTester tester) async {
      await register(tester, speaker('spk-aaaaaa'));
      await register(tester, speaker('spk-bbbbbb'));
      await addRecording(tester, recording('r1', 'spk-aaaaaa', text: 'ꤊꤢ'));
      await addRecording(tester, recording('r2', 'spk-aaaaaa', text: 'ꤊꤢꤧ'));
      await addRecording(tester, recording('r3', 'spk-aaaaaa', text: 'ꤊ'));
      await openOverBlank(tester, const ValidateStartScreen());
      await tester.tap(find.text('spk-bbbbbb'));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('a clip stops when its screen is closed', (tester) async {
      await openOverBlank(tester, Scaffold(body: PlayButton(path: '/made-up.wav')));
      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      expect(player.isPlaying, isTrue);

      navigator(tester).pop();
      await tester.pumpAndSettle();
      expect(player.isPlaying, isFalse);
    });

    testWidgets('a clip plays on when its button scrolls out of view', (tester) async {
      await tester.pumpWidget(
        app(
          Scaffold(
            body: ListView(
              children: [
                PlayButton(path: '/made-up.wav'),
                for (var row = 0; row < 40; row++) SizedBox(height: 100, child: Text('row $row')),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Play'));
      await tester.pump();

      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.byType(PlayButton), findsNothing);
      expect(player.isPlaying, isTrue);
    });

    testWidgets('checking plays the first recording without a tap, showing Stop while it plays', (tester) async {
      await openCheck(tester);

      expect(player.played, [audioOf('r1')]);
      expect(find.byTooltip('Stop'), findsOneWidget);
    });

    testWidgets('after Good, and after Bad, checking plays the next recording without a tap', (tester) async {
      await openCheck(tester);

      await judge(tester, 'Good');
      expect(player.played, [audioOf('r1'), audioOf('r2')]);
      expect(player.isPlaying, isTrue);

      await judge(tester, 'Bad');
      expect(player.played, [audioOf('r1'), audioOf('r2'), audioOf('r3')]);
      expect(player.isPlaying, isTrue);
    });

    testWidgets('judging the last recording while it plays stops it', (tester) async {
      await openCheck(tester);
      await judge(tester, 'Good');
      await judge(tester, 'Good');
      expect(player.isPlaying, isTrue);

      await judge(tester, 'Good');
      expect(find.text('Nothing to check.'), findsOneWidget);
      expect(player.isPlaying, isFalse);
    });

    testWidgets('tapping Play after a recording has played plays it again', (tester) async {
      await openCheck(tester);
      player.finish();
      await tester.pumpAndSettle();
      expect(find.byTooltip('Play'), findsOneWidget);

      await tester.tap(find.byTooltip('Play'));
      await tester.pump();

      expect(player.played, [audioOf('r1'), audioOf('r1')]);
      expect(find.byTooltip('Stop'), findsOneWidget);
    });

    testWidgets('leaving checking while a recording plays stops it', (tester) async {
      await openCheck(tester);
      expect(player.isPlaying, isTrue);

      navigator(tester).pop();
      await tester.pumpAndSettle();

      expect(player.isPlaying, isFalse);
    });

    testWidgets('changing the checker while a recording plays stops it', (tester) async {
      await openCheck(tester);
      expect(player.isPlaying, isTrue);

      await tester.tap(find.widgetWithText(ActionChip, 'spk-bbbbbb'));
      await tester.pumpAndSettle();

      expect(find.text('Who is checking?'), findsOneWidget);
      expect(player.isPlaying, isFalse);
    });

    testWidgets('a play button plays nothing until tapped', (tester) async {
      await tester.pumpWidget(app(Scaffold(body: PlayButton(path: '/made-up.wav'))));
      await tester.pump();
      expect(player.played, isEmpty);
      expect(find.byTooltip('Play'), findsOneWidget);
    });
  });
}
