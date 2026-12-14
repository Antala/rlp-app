import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/language_pack.dart';

Map<String, dynamic> validPack() => {
  'id': 'demo',
  'name': 'Demo',
  'languages': [
    {'code': 'kyu', 'name': 'Western Kayah'},
    {'code': 'eky', 'name': 'Eastern Kayah'},
  ],
  'scripts': [
    {'code': 'Kali', 'name': 'Kayah Li', 'font': 'NotoSansKayahLi'},
    {'code': 'Latn', 'name': 'Latin'},
  ],
  'asr_models': [
    {
      'id': 'model-1',
      'languages': ['kyu'],
      'url': 'https://example.org/model',
      'files': [
        {
          'name': 'model.int8.onnx',
          'bytes': 365352120,
          'sha256': 'e7c4e54ee4c4c47829cc6667d5d00ed8ea7bef1dcfeef0fce766f77752a2726c',
        },
        {
          'name': 'tokens.txt',
          'bytes': 86423,
          'sha256': 'a7a044c52cb29cbe8b0dc1953e92cefd4ca16b0ed968177b6beab21f9a7d0b31',
        },
      ],
      'licence': 'Apache-2.0',
      'size_mb': 365,
    },
  ],
  'topics': [
    {
      'id': 'health',
      'english': 'Health',
      'icon': 'health',
      'text': {'Kali': ''},
    },
    {'id': 'school', 'english': 'School', 'icon': 'not-an-icon'},
  ],
  'prompts': [
    {
      'id': 'need-doctor',
      'topic': 'health',
      'english': 'I need to see a doctor',
      'text': {'Kali': ''},
    },
    {'id': 'where-school', 'topic': 'school', 'english': 'Where is the school?', 'text': {}},
  ],
};

LanguagePack parse(Map<String, dynamic> json) => LanguagePack.parse(jsonEncode(json));

void main() {
  test('parses every section of a valid pack', () {
    final pack = parse(validPack());

    expect(pack.id, 'demo');
    expect(pack.languages.map((language) => language.code), ['kyu', 'eky']);
    expect(pack.scripts.first.font, 'NotoSansKayahLi');
    expect(pack.scripts.last.font, isNull);
    expect(pack.asrModels.single.languages, ['kyu']);
    expect(pack.asrModels.single.fileUrls, [
      'https://example.org/model/model.int8.onnx',
      'https://example.org/model/tokens.txt',
    ]);
    expect(pack.asrModels.single.files.last.name, 'tokens.txt');
    expect(pack.asrModels.single.files.last.bytes, 86423);
    expect(pack.asrModels.single.files.last.sha256, 'a7a044c52cb29cbe8b0dc1953e92cefd4ca16b0ed968177b6beab21f9a7d0b31');
    expect(pack.asrModels.single.totalBytes, 365352120 + 86423);
    expect(pack.topics.map((topic) => topic.id), ['health', 'school']);
    expect(pack.topics.first.english, 'Health');
    expect(pack.topics.first.icon, 'health');
    expect(pack.topics.first.textIn('Kali'), '');
    expect(pack.topics.last.icon, 'not-an-icon');
    expect(pack.prompts.first.topic, 'health');
    expect(pack.topic('school').english, 'School');
    expect(pack.prompts.last.textIn('Kali'), '');
  });

  test('treats empty prompt text as missing', () {
    final prompt = parse(validPack()).prompts.first;
    expect(prompt.textIn('Kali'), '');
    expect(prompt.hasTextIn('Kali'), isFalse);
  });

  test('names a language by its code', () {
    final pack = parse(validPack());
    expect(pack.languageName('eky'), 'Eastern Kayah');
    expect(pack.languageName('xyz'), 'xyz');
  });

  test('names the prompt that uses an undeclared topic', () {
    final json = validPack();
    (json['prompts'] as List).first['topic'] = 'sport';
    expect(
      () => parse(json),
      throwsA(isA<LanguagePackException>().having((error) => error.message, 'message', contains('need-doctor'))),
    );
  });

  void expectRejected(void Function(Map<String, dynamic> json) spoil, String reason) {
    final json = validPack();
    spoil(json);
    expect(() => parse(json), throwsA(isA<LanguagePackException>()), reason: reason);
  }

  test('rejects malformed packs', () {
    expect(() => LanguagePack.parse('not json'), throwsA(isA<LanguagePackException>()));
    expectRejected((json) => json.remove('id'), 'missing id');
    expectRejected((json) => json['languages'] = [], 'no languages');
    expectRejected((json) => json['scripts'] = [], 'no scripts');
    expectRejected((json) => (json['prompts'] as List).first['topic'] = 'sport', 'unknown topic');
    expectRejected((json) => json['topics'] = [], 'no topics');
    expectRejected((json) => (json['topics'] as List).last['id'] = 'health', 'duplicate topic id');
    expectRejected((json) => (json['topics'] as List).add({'id': 'work', 'english': 'Work'}), 'topic with no prompts');
    expectRejected(
      (json) => (json['topics'] as List).first['text'] = {'Cyrl': 'x'},
      'topic text in an undeclared script',
    );
    expectRejected((json) => (json['prompts'] as List).last['id'] = 'need-doctor', 'duplicate prompt id');
    expectRejected(
      (json) => (json['prompts'] as List).first['text'] = {'Cyrl': 'x'},
      'text in a script the pack does not declare',
    );
    expectRejected(
      (json) => (json['asr_models'] as List).first['languages'] = ['abc'],
      'model for a language the pack does not declare',
    );
    expectRejected((json) => (json['languages'] as List).add({'code': 'und', 'name': 'x'}), 'reserved language code');
    expectRejected((json) => (json['prompts'] as List).first['english'] = '', 'empty english');
    expectRejected(
      (json) => (json['asr_models'] as List).first['files'] = ['model.int8.onnx', 'tokens.txt'],
      'model file without size and checksum',
    );
    expectRejected(
      (json) => ((json['asr_models'] as List).first['files'] as List).first['sha256'] = 'abc',
      'malformed checksum',
    );
    expectRejected(
      (json) => ((json['asr_models'] as List).first['files'] as List).first['bytes'] = 0,
      'empty model file',
    );
  });

  group('bundled Karenni pack', () {
    late LanguagePack pack;

    setUpAll(() {
      pack = LanguagePack.parse(File('assets/languages/karenni.json').readAsStringSync());
    });

    test('declares the three Karenni varieties and three scripts', () {
      expect(pack.languages.map((language) => language.code), ['kyu', 'eky', 'pdu']);
      expect(pack.scripts.map((script) => script.code), ['Kali', 'Latn', 'Mymr']);
      expect(pack.scripts.first.font, 'NotoSansKayahLi');
    });

    test('seeds 40 to 60 prompts across its four topics', () {
      expect(pack.prompts.length, inInclusiveRange(40, 60));
      expect(pack.topics.map((topic) => topic.id), ['health', 'school', 'government', 'everyday']);
    });

    test('leaves the Kayah text for the community to fill', () {
      for (final prompt in pack.prompts) {
        for (final script in pack.scripts) {
          expect(prompt.hasTextIn(script.code), isFalse, reason: prompt.id);
        }
      }
    });

    test('offers the Omnilingual model for Western Kayah only', () {
      final model = pack.asrModels.single;
      expect(model.languages, ['kyu']);
      expect(model.fileUrls.every((url) => url.startsWith('https://')), isTrue);
      expect(model.files.map((file) => file.name), ['model.int8.onnx', 'tokens.txt']);
      expect(model.files.every((file) => file.bytes > 0 && file.sha256.length == 64), isTrue);
    });
  });
}
