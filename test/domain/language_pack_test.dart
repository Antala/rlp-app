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
      'files': ['model.int8.onnx', 'tokens.txt'],
      'licence': 'Apache-2.0',
      'size_mb': 365,
    },
  ],
  'prompts': [
    {
      'id': 'need-doctor',
      'category': 'health',
      'english': 'I need to see a doctor',
      'text': {'Kali': ''},
    },
    {'id': 'where-school', 'category': 'school', 'english': 'Where is the school?', 'text': {}},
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
    expect(pack.prompts.first.category, PromptCategory.health);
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
    expectRejected((json) => (json['prompts'] as List).first['category'] = 'sport', 'unknown category');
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

    test('seeds 40 to 60 prompts across all four categories', () {
      expect(pack.prompts.length, inInclusiveRange(40, 60));
      expect(pack.prompts.map((prompt) => prompt.category).toSet(), PromptCategory.values.toSet());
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
    });
  });
}
