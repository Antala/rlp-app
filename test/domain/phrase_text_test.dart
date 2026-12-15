import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/domain/phrase_text.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/speaker.dart';

const prompt = Prompt(id: 'hello', topic: 'everyday', english: 'Hello', text: {'Kali': ''});

Recording recording(
  String id,
  String text,
  TextStatus status, {
  String script = 'Kali',
  String speaker = 'spk-aaaaaa',
  String? promptId = 'hello',
}) => Recording(
  id: id,
  language: 'kyu',
  script: script,
  text: text,
  textStatus: status,
  english: promptId == null ? null : 'Hello',
  mode: RecordingMode.phrase,
  promptId: promptId,
  speaker: speaker,
  durationSeconds: 1,
  recordedOn: CalendarDate(2026, 12, 14),
  appVersion: '1.0.0',
);

Speaker speaker(String id, Set<ConsentScope> scopes) =>
    Speaker(id: id, variety: 'kyu', scopes: scopes, hasConsentAudio: false, consentedOn: CalendarDate(2026, 12, 14));

void main() {
  group('phraseText', () {
    test('prefers the pack text', () {
      const written = Prompt(id: 'hello', topic: 'everyday', english: 'Hello', text: {'Kali': 'ꤒ'});
      expect(phraseText(written, 'Kali', [recording('r1', 'ꤓ', TextStatus.validated)]), 'ꤒ');
    });

    test('falls back to validated, then transcribed recording text in that script', () {
      expect(
        phraseText(prompt, 'Kali', [
          recording('r1', 'ꤓ', TextStatus.transcribed),
          recording('r2', 'ꤔ', TextStatus.validated),
          recording('r3', 'Latin', TextStatus.validated, script: 'Latn'),
        ]),
        'ꤔ',
      );
      expect(phraseText(prompt, 'Kali', [recording('r1', 'ꤓ', TextStatus.transcribed)]), 'ꤓ');
    });

    test('is empty when nobody has written it', () {
      expect(phraseText(prompt, 'Kali', [recording('r1', '', TextStatus.none)]), '');
    });
  });

  group('readingTexts', () {
    final pack = LanguagePack(
      id: 'demo',
      name: 'Demo',
      consentExplanation: const ConsentExplanation(version: 'demo-1', english: 'Made-up explanation.'),
      languages: const [PackLanguage(code: 'kyu', name: 'Western Kayah')],
      scripts: const [PackScript(code: 'Kali', name: 'Kayah Li')],
      asrModels: const [],
      topics: const [PromptTopic(id: 'health', english: 'Health', icon: 'health', text: {})],
      prompts: const [
        Prompt(id: 'p1', topic: 'health', english: 'Doctor', text: {'Kali': 'ꤊ'}),
        Prompt(id: 'p2', topic: 'health', english: 'Nurse', text: {}),
      ],
    );

    test('offers pack text and confirmed text from speakers who allowed it to be shown', () {
      final texts = readingTexts(
        pack: pack,
        script: 'Kali',
        recordings: [
          recording('r1', 'ꤊ', TextStatus.validated, promptId: 'p1'),
          recording('r2', 'ꤋ', TextStatus.transcribed, promptId: null),
          recording('r3', 'ꤌ', TextStatus.transcribed, speaker: 'spk-bbbbbb'),
          recording('r4', 'ꤍ', TextStatus.none),
        ],
        speakers: {
          'spk-aaaaaa': speaker('spk-aaaaaa', {ConsentScope.phrasebook}),
          'spk-bbbbbb': speaker('spk-bbbbbb', {ConsentScope.training}),
        },
      );
      expect(texts.map((text) => text.text), ['ꤊ', 'ꤋ']);
      expect(texts.first.promptId, 'p1');
      expect(texts.first.english, 'Doctor');
      expect(texts.last.promptId, isNull);
    });
  });
}
