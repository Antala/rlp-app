import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/installed_packs.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/domain/picture_library.dart';
import 'package:rlp_app/ui/common.dart';

import '../support/packs.dart';

PromptTopic topicWithIcon(String icon) => PromptTopic(id: 'topic', english: 'Topic', icon: icon, text: const {});

void main() {
  test('a topic shows the icon it names, or a speech bubble for a name the app does not know', () {
    expect(topicIcon(topicWithIcon('health')), Icons.local_hospital);
    expect(topicIcon(topicWithIcon('not-an-icon')), Icons.chat_bubble);
    expect(topicIcon(topicWithIcon('')), Icons.chat_bubble);
  });

  test('every Karenni topic has an icon of its own', () {
    final pack = karenniPack();
    final generic = pack.topics.where((topic) => topic.id != 'everyday' && topicIcon(topic) == Icons.chat_bubble);
    expect(generic.map((topic) => topic.id), isEmpty);
  });

  String textOf(LicenseEntry entry) => entry.paragraphs.map((paragraph) => paragraph.text).join('\n');

  test('the licences credit the photo library, and every photo in it, whatever packs are installed', () {
    final entries = pictureLicences(pictureLibrary(), const []).toList();
    expect(entries.map((entry) => entry.packages), [
      ['Wikimedia Commons'],
    ]);
    final text = textOf(entries.single);
    expect(text, contains('Photos from Wikimedia Commons'));
    expect(text, contains('CC-BY-4.0'));
    expect(text, contains('https://commons.wikimedia.org/'));
    expect(text, contains('clock.jpg: "'));
    expect(RegExp(r'^\S+\.jpg: ', multiLine: true).allMatches(text), hasLength(pictureLibrary().credits.length));
  });

  const madeUpLibrary = PictureLibrary(
    source: PackSource(id: 'library', name: 'Made-up Photos', licence: 'CC0-1.0'),
    credits: {},
  );

  test('the licences credit each of a pack\'s own pictures', () {
    const pack = LanguagePack(
      id: 'p',
      name: 'P',
      consentExplanation: ConsentExplanation(version: 'p-1', english: 'Made-up explanation.'),
      languages: [],
      scripts: [],
      asrModels: [],
      topics: [],
      sources: [PackSource(id: 'commons', name: 'Wikimedia Commons', licence: 'Various')],
      prompts: [
        Prompt(
          id: 'bread',
          topic: 'food',
          english: 'Bread',
          text: {},
          picture: FilePicture(path: 'pictures/bread.jpg', source: 'commons', credit: 'Loaf by A. Baker, CC BY 4.0'),
        ),
        Prompt(
          id: 'rice',
          topic: 'food',
          english: 'Rice',
          text: {},
          picture: FilePicture(path: 'pictures/rice.jpg', source: 'commons', credit: 'Rice by B. Grower, CC0'),
        ),
        Prompt(id: 'clock', topic: 'food', english: 'Clock', text: {}, picture: LibraryPicture('clock.jpg')),
      ],
    );
    final entries = pictureLicences(madeUpLibrary, [pack]).toList();
    expect(entries.map((entry) => entry.packages.single), ['Made-up Photos', 'Wikimedia Commons']);
    final text = textOf(entries.last);
    expect(text, contains('Bread: Loaf by A. Baker, CC BY 4.0'));
    expect(text, contains('Rice: Rice by B. Grower, CC0'));
    expect(text, isNot(contains('Clock')));
  });

  test('the licences credit each badge that is the pack\'s own', () {
    const pack = LanguagePack(
      id: 'p',
      name: 'P',
      consentExplanation: ConsentExplanation(version: 'p-1', english: 'Made-up explanation.'),
      languages: [],
      scripts: [],
      asrModels: [],
      topics: [],
      prompts: [],
      sources: [PackSource(id: 'community', name: 'The community', licence: 'CC-BY-4.0')],
      badges: [FilePicture(path: 'badges/drum.png', source: 'community', credit: 'Drum by C. Maker')],
      completionBadge: FilePicture(path: 'badges/pole.png', source: 'community', credit: 'Pole by D. Carver'),
    );
    final text = textOf(pictureLicences(madeUpLibrary, [pack]).last);
    expect(text, contains('Badge 1: Drum by C. Maker'));
    expect(text, contains('Completion badge: Pole by D. Carver'));
  });

  test('the licences hold each pack font\'s own licence text', () async {
    final entries = await fontLicences([karenniInstalled()]).toList();
    expect(entries.single.packages, ['Noto Sans Kayah Li']);
    expect(textOf(entries.single), contains('SIL OPEN FONT LICENSE'));
  });

  test('the licences are read from the packs installed when asked, not when the app started', () async {
    var installed = <InstalledPack>[];
    Stream<LicenseEntry> licences() =>
        appLicences(library: () async => madeUpLibrary, installed: () async => installed);

    expect((await licences().toList()).map((entry) => entry.packages.single), ['Made-up Photos']);
    installed = [karenniInstalled()];
    expect((await licences().toList()).map((entry) => entry.packages.single), ['Made-up Photos', 'Noto Sans Kayah Li']);
  });

  testWidgets('a big tile is a soft surface with an icon in the primary colour', (tester) async {
    final theme = ThemeData(colorSchemeSeed: const Color(0xFF00696E));
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: BigTile(icon: Icons.mic, label: 'Record', onTap: () {}),
      ),
    );
    final colours = theme.colorScheme;
    expect(tester.widget<Card>(find.byType(Card)).color, colours.surfaceContainerHigh);
    expect(tester.widget<Icon>(find.byIcon(Icons.mic)).color, colours.primary);
    expect(tester.widget<Text>(find.text('Record')).style?.color, colours.onSurface);
  });
}
