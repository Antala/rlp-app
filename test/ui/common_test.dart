import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/ui/common.dart';

PromptTopic topicWithIcon(String icon) => PromptTopic(id: 'topic', english: 'Topic', icon: icon, text: const {});

void main() {
  test('a topic shows the icon it names, or a speech bubble for a name the app does not know', () {
    expect(topicIcon(topicWithIcon('health')), Icons.local_hospital);
    expect(topicIcon(topicWithIcon('not-an-icon')), Icons.chat_bubble);
    expect(topicIcon(topicWithIcon('')), Icons.chat_bubble);
  });

  test('every Karenni topic has an icon of its own', () {
    final pack = LanguagePack.parse(File('assets/languages/karenni.json').readAsStringSync());
    final generic = pack.topics.where((topic) => topic.id != 'everyday' && topicIcon(topic) == Icons.chat_bubble);
    expect(generic.map((topic) => topic.id), isEmpty);
  });

  test('the licences credit every picture source with its attribution and licence', () async {
    final pack = LanguagePack.parse(File('assets/languages/karenni.json').readAsStringSync());
    final entries = pictureLicences([pack]).toList();
    expect(entries.map((entry) => entry.packages), [
      ['Wikimedia Commons'],
    ]);
    final text = entries.single.paragraphs.map((paragraph) => paragraph.text).join('\n');
    expect(text, contains('Photos from Wikimedia Commons'));
    expect(text, contains('CC-BY-4.0'));
    expect(text, contains('https://commons.wikimedia.org/'));
    expect(text, contains('Clock: "'));
  });

  test('the licences credit each picture that names its own credit', () {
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
          picture: PackPicture(file: 'bread.jpg', source: 'commons', credit: 'Loaf by A. Baker, CC BY 4.0'),
        ),
        Prompt(
          id: 'rice',
          topic: 'food',
          english: 'Rice',
          text: {},
          picture: PackPicture(file: 'rice.jpg', source: 'commons', credit: 'Rice by B. Grower, CC0'),
        ),
      ],
    );
    final text = pictureLicences([pack]).single.paragraphs.map((paragraph) => paragraph.text).join('\n');
    expect(text, contains('Bread: Loaf by A. Baker, CC BY 4.0'));
    expect(text, contains('Rice: Rice by B. Grower, CC0'));
  });

  test('the licences credit each badge that names its own credit', () {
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
      badges: [PackPicture(file: 'drum.png', source: 'community', credit: 'Drum by C. Maker')],
      completionBadge: PackPicture(file: 'pole.png', source: 'community', credit: 'Pole by D. Carver'),
    );
    final text = pictureLicences([pack]).single.paragraphs.map((paragraph) => paragraph.text).join('\n');
    expect(text, contains('Badge 1: Drum by C. Maker'));
    expect(text, contains('Completion badge: Pole by D. Carver'));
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
