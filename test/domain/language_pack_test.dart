import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/domain/prompt_search.dart';

final explanationAudio = List<int>.generate(64, (index) => index);

Map<String, dynamic> consentAudio(String language) => {
  'file': 'assets/consent/$language.wav',
  'bytes': explanationAudio.length,
  'sha256': sha256.convert(explanationAudio).toString(),
};

Map<String, dynamic> validPack() => {
  'id': 'demo',
  'name': 'Demo',
  'consent_explanation': {
    'version': 'demo-1',
    'english': 'A made-up explanation of who keeps the recordings.',
    'languages': {
      'kyu': {'text': 'Made-up Western Kayah explanation', 'audio': consentAudio('kyu')},
      'eky': {'text': 'Made-up Eastern Kayah explanation', 'audio': consentAudio('eky')},
    },
  },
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
  'regions': [
    {'code': 'NZ', 'name': 'New Zealand'},
    {'code': 'AU', 'name': 'Australia'},
  ],
  'sources': [
    {
      'id': 'openmoji',
      'name': 'OpenMoji',
      'url': 'https://openmoji.org/',
      'licence': 'CC-BY-SA-4.0',
      'attribution': 'Emoji designed by OpenMoji. License: CC BY-SA 4.0',
    },
    {'id': 'rlp', 'name': 'Refugee Language Project', 'licence': 'CC0-1.0'},
  ],
  'prompts': [
    {
      'id': 'need-doctor',
      'topic': 'health',
      'english': 'I need to see a doctor',
      'text': {'Kali': ''},
      'keywords': ['GP', 'clinic'],
      'picture': {
        'file': 'assets/pictures/openmoji/1FA7A.svg',
        'source': 'openmoji',
        'credit': 'Stethoscope by OpenMoji',
      },
    },
    {'id': 'where-school', 'topic': 'school', 'english': 'Where is the school?', 'text': {}},
    {
      'id': 'call-111',
      'topic': 'health',
      'english': 'Call 111',
      'text': {},
      'regions': ['NZ'],
    },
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

  test('reads the countries a pack declares and the countries a prompt is for', () {
    final pack = parse(validPack());
    expect(pack.regions.map((region) => region.code), ['NZ', 'AU']);
    expect(pack.regions.first.name, 'New Zealand');
    expect(pack.prompts.first.regions, isEmpty);
    expect(pack.prompts.last.regions, ['NZ']);
  });

  test('offers the prompts for every country and those for the chosen one', () {
    final pack = parse(validPack());
    expect(pack.promptsIn('NZ').map((prompt) => prompt.id), ['need-doctor', 'where-school', 'call-111']);
    expect(pack.promptsIn('AU').map((prompt) => prompt.id), ['need-doctor', 'where-school']);
  });

  test('a pack without countries needs none', () {
    final json = validPack()..remove('regions');
    (json['prompts'] as List).removeLast();
    final pack = parse(json);
    expect(pack.regions, isEmpty);
    expect(pack.promptsIn(null), hasLength(2));
  });

  test('reads a prompt\'s picture and the sources pictures come from', () {
    final pack = parse(validPack());
    expect(pack.prompts.first.picture!.file, 'assets/pictures/openmoji/1FA7A.svg');
    expect(pack.prompts.first.picture!.credit, 'Stethoscope by OpenMoji');
    expect(pack.prompts.last.picture, isNull);
    expect(pack.pictureSources.map((source) => source.name), ['OpenMoji']);
    expect(pack.pictureSources.single.attribution, 'Emoji designed by OpenMoji. License: CC BY-SA 4.0');
    expect(pack.pictureSources.single.licence, 'CC-BY-SA-4.0');
  });

  test('accepts pictures that are among the bundled files, and rejects a missing one', () {
    final pack = parse(validPack());
    pack.requirePicturesIn({'assets/pictures/openmoji/1FA7A.svg'});
    expect(
      () => pack.requirePicturesIn({'assets/pictures/openmoji/OTHER.svg'}),
      throwsA(isA<LanguagePackException>().having((error) => error.message, 'message', contains('need-doctor'))),
    );
  });

  Map<String, dynamic> packWithBadges() => validPack()
    ..['badges'] = [
      {'file': 'assets/badges/drum.png', 'source': 'rlp', 'credit': 'Drum by the community'},
      {'file': 'assets/badges/rice.png', 'source': 'rlp'},
    ];

  test('gives each milestone the pack\'s badges in turn, and none when it lists none', () {
    final pack = parse(packWithBadges());
    expect(pack.badgeSymbols(3).map((badge) => badge!.file), [
      'assets/badges/drum.png',
      'assets/badges/rice.png',
      'assets/badges/drum.png',
    ]);
    expect(pack.badgeSymbols(1).single!.credit, 'Drum by the community');
    expect(parse(validPack()).badgeSymbols(2), [null, null]);
  });

  test('gives the last milestone the completion badge when the pack has one', () {
    final json = packWithBadges()
      ..['completion_badge'] = {'file': 'assets/badges/pole.png', 'source': 'rlp', 'credit': 'Pole by the community'};
    final pack = parse(json);
    expect(pack.badgeSymbols(3).map((badge) => badge!.file), [
      'assets/badges/drum.png',
      'assets/badges/rice.png',
      'assets/badges/pole.png',
    ]);
    expect(pack.badgeSymbols(0), isEmpty);
    final onlyCompletion = validPack()..['completion_badge'] = {'file': 'assets/badges/pole.png', 'source': 'rlp'};
    expect(parse(onlyCompletion).badgeSymbols(2).map((badge) => badge?.file), [null, 'assets/badges/pole.png']);
  });

  test('checks the completion badge like the others', () {
    final json = validPack()..['completion_badge'] = {'file': 'assets/badges/pole.png', 'source': 'nowhere'};
    expect(
      () => parse(json),
      throwsA(isA<LanguagePackException>().having((error) => error.message, 'message', contains('Completion badge'))),
    );
    (json['completion_badge'] as Map)['source'] = 'rlp';
    final pack = parse(json);
    expect(pack.pictureSources.map((source) => source.id), ['openmoji', 'rlp']);
    expect(
      () => pack.requirePicturesIn({'assets/pictures/openmoji/1FA7A.svg'}),
      throwsA(
        isA<LanguagePackException>().having(
          (error) => error.message,
          'message',
          contains('missing completion badge assets/badges/pole.png'),
        ),
      ),
    );
  });

  test('credits the sources badges come from', () {
    expect(parse(packWithBadges()).pictureSources.map((source) => source.id), ['openmoji', 'rlp']);
  });

  test('rejects a badge from an unlisted source', () {
    final json = packWithBadges();
    ((json['badges'] as List).last as Map)['source'] = 'nowhere';
    expect(
      () => parse(json),
      throwsA(isA<LanguagePackException>().having((error) => error.message, 'message', contains('nowhere'))),
    );
  });

  test('rejects a badge that is not among the bundled files', () {
    final pack = parse(packWithBadges());
    pack.requirePicturesIn({'assets/pictures/openmoji/1FA7A.svg', 'assets/badges/drum.png', 'assets/badges/rice.png'});
    expect(
      () => pack.requirePicturesIn({'assets/pictures/openmoji/1FA7A.svg', 'assets/badges/drum.png'}),
      throwsA(isA<LanguagePackException>().having((error) => error.message, 'message', contains('rice.png'))),
    );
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
    expectRejected(
      (json) => ((json['prompts'] as List).first['picture'] as Map)['source'] = 'unlisted',
      'picture from an unlisted source',
    );
    expectRejected((json) => (json['sources'] as List).last['id'] = 'openmoji', 'duplicate source id');
    expectRejected((json) => (json['prompts'] as List).last['regions'] = ['FR'], 'prompt for an undeclared country');
    expectRejected((json) => (json['regions'] as List).first['code'] = 'nz', 'country code not two capitals');
    expectRejected((json) => (json['regions'] as List).last['code'] = 'NZ', 'duplicate country');
    expectRejected((json) => (json['prompts'] as List).last['regions'] = [], 'empty country list');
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

  test('reads the keywords a prompt can be found by, and rejects keywords that are not words', () {
    final pack = parse(validPack());
    expect(pack.prompts.first.keywords, ['GP', 'clinic']);
    expect(pack.prompts.last.keywords, isEmpty);

    final json = validPack();
    ((json['prompts'] as List).first as Map)['keywords'] = [111];
    expect(() => parse(json), throwsA(isA<LanguagePackException>()));
  });

  group('consent explanation', () {
    test('reads its version, English and each language\'s text and audio', () {
      final explanation = parse(validPack()).consentExplanation;
      expect(explanation.version, 'demo-1');
      expect(explanation.placeholder, isFalse);
      expect(explanation.english, 'A made-up explanation of who keeps the recordings.');
      expect(explanation.languages.keys, ['kyu', 'eky']);
      expect(explanation.languages['eky']!.text, 'Made-up Eastern Kayah explanation');
      expect(explanation.languages['kyu']!.audio!.file, 'assets/consent/kyu.wav');
      expect(explanation.languages['kyu']!.audio!.bytes, 64);
      expect(explanation.audio.map((audio) => audio.file), ['assets/consent/kyu.wav', 'assets/consent/eky.wav']);
    });

    test('a pack without one is rejected, saying so', () {
      expect(
        () => parse(validPack()..remove('consent_explanation')),
        throwsA(
          isA<LanguagePackException>().having((error) => error.message, 'message', contains('consent_explanation')),
        ),
      );
    });

    test('a placeholder may have English text only and no audio', () {
      final json = validPack();
      json['consent_explanation'] = {'version': 'placeholder-1', 'placeholder': true, 'english': 'Made-up text.'};
      final explanation = parse(json).consentExplanation;
      expect(explanation.placeholder, isTrue);
      expect(explanation.languages, isEmpty);
      expect(explanation.audio, isEmpty);

      json['consent_explanation'] = {
        'version': 'placeholder-1',
        'placeholder': true,
        'english': 'Made-up text.',
        'languages': {
          'kyu': {'text': 'Made-up text'},
        },
      };
      expect(parse(json).consentExplanation.languages['kyu']!.audio, isNull);
    });

    test('accepts a version of up to 64 characters, counting one outside the basic plane as one', () {
      final version = '${'v' * 63}\u{1F333}';
      expect(version.length, 65);
      final json = validPack();
      (json['consent_explanation'] as Map)['version'] = version;
      expect(parse(json).consentExplanation.version, version);
    });

    test('rejects a version over 64 characters or with surrounding space', () {
      Map<String, dynamic> explanation(Map<String, dynamic> json) =>
          json['consent_explanation'] as Map<String, dynamic>;
      expectRejected((json) => explanation(json)['version'] = 'v' * 65, '65 characters');
      expectRejected((json) => explanation(json)['version'] = '${'v' * 64}\u{1F333}', '65 characters, one astral');
      expectRejected((json) => explanation(json)['version'] = ' demo-1', 'leading space');
      expectRejected((json) => explanation(json)['version'] = 'demo-1\n', 'trailing newline');
    });

    test('finds the explanation in a speaker\'s language, or none for a language it lacks', () {
      final explanation = parse(validPack()).consentExplanation;
      expect(explanation.inLanguage('eky')!.text, 'Made-up Eastern Kayah explanation');
      expect(explanation.inLanguage('other'), isNull);
    });

    test('rejects a malformed explanation', () {
      Map<String, dynamic> explanation(Map<String, dynamic> json) =>
          json['consent_explanation'] as Map<String, dynamic>;
      Map<String, dynamic> language(Map<String, dynamic> json, String code) =>
          (explanation(json)['languages'] as Map)[code] as Map<String, dynamic>;
      expectRejected((json) => explanation(json).remove('version'), 'no version');
      expectRejected((json) => explanation(json)['version'] = 3, 'version not text');
      expectRejected((json) => explanation(json).remove('english'), 'no English text');
      expectRejected((json) => explanation(json)['placeholder'] = 'yes', 'placeholder not true or false');
      expectRejected((json) => (explanation(json)['languages'] as Map).remove('eky'), 'a pack language missing');
      expectRejected((json) => language(json, 'kyu').remove('audio'), 'a real explanation without audio');
      expectRejected((json) => language(json, 'kyu')['text'] = '', 'empty text');
      expectRejected(
        (json) => (explanation(json)['languages'] as Map)['abc'] = {'text': 'x', 'audio': consentAudio('abc')},
        'a language the pack does not declare',
      );
      expectRejected((json) => (language(json, 'kyu')['audio'] as Map)['sha256'] = 'abc', 'malformed checksum');
      expectRejected((json) => (language(json, 'kyu')['audio'] as Map)['bytes'] = 0, 'empty audio');
      expectRejected((json) => (language(json, 'kyu')['audio'] as Map).remove('file'), 'audio without a file');
    });

    test('accepts bundled audio that matches its size and checksum, and rejects any other', () async {
      final pack = parse(validPack());
      final bundled = {'assets/consent/kyu.wav', 'assets/consent/eky.wav'};
      Future<List<int>> read(String file) async => explanationAudio;

      await pack.requireConsentAudioIn(bundled, read);
      await expectLater(
        pack.requireConsentAudioIn({'assets/consent/kyu.wav'}, read),
        throwsA(isA<LanguagePackException>().having((error) => error.message, 'message', contains('eky.wav'))),
      );
      await expectLater(
        pack.requireConsentAudioIn(bundled, (file) async => [...explanationAudio]..[0] = 99),
        throwsA(isA<LanguagePackException>()),
      );
      await expectLater(
        pack.requireConsentAudioIn(bundled, (file) async => explanationAudio.sublist(1)),
        throwsA(isA<LanguagePackException>()),
      );
    });
  });

  group('bundled Karenni pack', () {
    late LanguagePack pack;

    setUpAll(() {
      pack = LanguagePack.parse(File('assets/languages/karenni.json').readAsStringSync());
    });

    test('has every picture it names, each from a listed source', () {
      final files = {for (final file in Directory('assets').listSync(recursive: true).whereType<File>()) file.path};
      pack.requirePicturesIn(files);
      expect(pack.prompts.where((prompt) => prompt.picture != null), hasLength(greaterThanOrEqualTo(150)));
      expect(pack.pictureSources.map((source) => source.id), ['wikimedia-commons']);
    });

    test('finds the intended prompt for at least 27 of 30 searches a volunteer might type', () {
      const searches = {
        'doctor': 'need-doctor',
        'GP': 'gp-appointment',
        'headache': 'have-headache',
        'head hurts': 'have-headache',
        'fever': 'have-fever',
        'temperature': 'have-fever',
        'painkiller': 'need-something-for-pain',
        'pregnant': 'im-pregnant',
        'allergy': 'allergic-reaction',
        'toilet blocked': 'toilet-blocked',
        'interpreter': 'need-interpreter',
        'teacher': 'meet-teacher',
        'child sick': 'child-is-sick',
        'child late': 'child-late-today',
        'uniform': 'school-uniform',
        'pick up child': 'pick-up-early',
        'how much': 'how-much-cost',
        'price': 'how-much-cost',
        'nappy': 'need-nappies',
        'rice': 'where-buy-rice',
        'bus stop': 'where-bus-stop',
        'cash': 'banknotes',
        'bank card': 'lost-bank-card',
        'rent': 'how-much-rent',
        'heater': 'heater-broken',
        'phone number': 'your-phone-number',
        'address': 'my-address-is',
        'ambulance': 'call-111',
        'stole': 'was-robbed',
        'job': 'any-jobs',
      };
      final missed = [
        for (final MapEntry(key: query, value: id) in searches.entries)
          if (!pack.prompts.any((prompt) => prompt.id == id && matchesSearch(prompt, '', query))) query,
      ];
      expect(missed, hasLength(lessThanOrEqualTo(3)), reason: 'missed: $missed');
    });

    test('credits every CC BY picture with its title, a named author, its licence and its page', () {
      final credit = RegExp(r'^"[^"]+" by (.+), CC BY \d\.\d, https://commons\.wikimedia\.org/wiki/File:\S+$');
      final uncredited = [
        for (final prompt in pack.prompts)
          if (prompt.picture?.credit case final text? when text.contains('CC BY'))
            if (credit.firstMatch(text)?.group(1) case final author
                when author == null || author.contains('Unknown') || author.contains('(talk'))
              prompt.id,
      ];
      expect(uncredited, isEmpty);
    });

    test('ships a placeholder consent explanation, in English, naming Antala and the planned trust', () {
      final explanation = pack.consentExplanation;
      expect(explanation.placeholder, isTrue);
      expect(explanation.audio, isEmpty);
      expect(explanation.english, contains('Antala'));
      expect(explanation.english, contains('trust'));
      expect(explanation.english, contains('still to be agreed with the community'));
      expect(explanation.english, isNot(contains('TODO')));
    });

    test('declares the three Karenni varieties and three scripts', () {
      expect(pack.languages.map((language) => language.code), ['kyu', 'eky', 'pdu']);
      expect(pack.scripts.map((script) => script.code), ['Kali', 'Latn', 'Mymr']);
      expect(pack.scripts.first.font, 'NotoSansKayahLi');
    });

    test('covers the situations a newly arrived family meets, with New Zealand phrases marked', () {
      expect(pack.prompts.length, greaterThanOrEqualTo(400));
      expect(
        pack.topics.map((topic) => topic.id),
        containsAll(['emergency', 'health', 'housing', 'shopping', 'money', 'work', 'school', 'transport']),
      );
      expect(pack.regions.map((region) => region.code), ['NZ']);
      expect(pack.prompts.where((prompt) => prompt.regions.isNotEmpty), isNotEmpty);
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
