import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/domain/prompt_search.dart';

import '../support/packs.dart';

/// Made-up contents for a pack file at [path].
List<int> contentsOf(String path) => utf8.encode('made-up contents of $path');

/// The `files` entry for [path], matching [contentsOf].
Map<String, dynamic> listed(String path) => {
  'path': path,
  'bytes': contentsOf(path).length,
  'sha256': sha256.convert(contentsOf(path)).toString(),
};

Map<String, dynamic> validPack() => {
  'format': 1,
  'id': 'demo',
  'version': '2026-12-17',
  'name': 'Demo',
  'files': [
    listed('fonts/demo-regular.ttf'),
    listed('fonts/demo-bold.ttf'),
    listed('fonts/demo-ofl.txt'),
    listed('consent/kyu.m4a'),
    listed('consent/eky.m4a'),
    listed('pictures/stethoscope.png'),
  ],
  'consent_explanation': {
    'version': 'demo-1',
    'english': 'A made-up explanation of who keeps the recordings.',
    'languages': <String, dynamic>{
      'kyu': <String, dynamic>{'text': 'Made-up Western Kayah explanation', 'audio': 'consent/kyu.m4a'},
      'eky': <String, dynamic>{'text': 'Made-up Eastern Kayah explanation', 'audio': 'consent/eky.m4a'},
    },
  },
  'languages': [
    {'code': 'kyu', 'name': 'Western Kayah'},
    {'code': 'eky', 'name': 'Eastern Kayah'},
  ],
  'scripts': [
    {
      'code': 'Kali',
      'name': 'Kayah Li',
      'font': {
        'name': 'Demo Sans',
        'files': ['fonts/demo-regular.ttf', 'fonts/demo-bold.ttf'],
        'licence': 'fonts/demo-ofl.txt',
      },
    },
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
      'picture': {'file': 'pictures/stethoscope.png', 'source': 'openmoji', 'credit': 'Stethoscope by OpenMoji'},
    },
    {
      'id': 'where-school',
      'topic': 'school',
      'english': 'Where is the school?',
      'text': {},
      'picture': {'library': 'school.jpg'},
    },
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

/// Names a picture for comparison: its library name, or its pack file's path.
String? describe(PackPicture? picture) => switch (picture) {
  LibraryPicture(:final name) => 'library:$name',
  FilePicture(:final path) => 'file:$path',
  null => null,
};

Matcher refusedSaying(String text) =>
    throwsA(isA<LanguagePackException>().having((error) => error.message, 'message', contains(text)));

void main() {
  test('parses every section of a valid pack', () {
    final pack = parse(validPack());

    expect(pack.id, 'demo');
    expect(pack.version, '2026-12-17');
    expect(pack.languages.map((language) => language.code), ['kyu', 'eky']);
    expect(pack.scripts.first.font!.name, 'Demo Sans');
    expect(pack.scripts.first.font!.files, ['fonts/demo-regular.ttf', 'fonts/demo-bold.ttf']);
    expect(pack.scripts.first.font!.licence, 'fonts/demo-ofl.txt');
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

  test('lists every file of the pack with its size and checksum', () {
    final pack = parse(validPack());
    expect(pack.files.map((file) => file.path), [
      'fonts/demo-regular.ttf',
      'fonts/demo-bold.ttf',
      'fonts/demo-ofl.txt',
      'consent/kyu.m4a',
      'consent/eky.m4a',
      'pictures/stethoscope.png',
    ]);
    expect(pack.files.first.bytes, contentsOf('fonts/demo-regular.ttf').length);
    expect(pack.files.first.sha256, sha256.convert(contentsOf('fonts/demo-regular.ttf')).toString());
  });

  test('a file nothing names is allowed', () {
    final json = validPack();
    (json['files'] as List).add(listed('notes/readme.txt'));
    expect(parse(json).files, hasLength(7));
  });

  test('names a script\'s font family after the pack and the script, so packs never share one', () {
    final pack = parse(validPack());
    expect(pack.fontFamily('Kali'), 'demo/Kali');
    expect(pack.fontFamily('Latn'), isNull);
  });

  group('format', () {
    test('a newer format is refused as needing a newer app, even when the rest does not parse', () {
      expect(
        () => LanguagePack.parse(jsonEncode({'format': 2})),
        throwsA(isA<PackFormatTooNewException>().having((error) => error.format, 'format', 2)),
      );
      expect(() => parse(validPack()..['format'] = 2), throwsA(isA<PackFormatTooNewException>()));
    });

    test('a missing or malformed format is refused as an invalid pack', () {
      for (final format in [null, '1', 0, 1.5]) {
        final json = validPack()..['format'] = format;
        expect(
          () => parse(json),
          throwsA(allOf(isA<LanguagePackException>(), isNot(isA<PackFormatTooNewException>()))),
          reason: '$format',
        );
      }
    });
  });

  group('id', () {
    test('accepts lower-case letters, digits and hyphens, starting with a letter or digit', () {
      for (final id in ['karenni', 'my-language', '9a', 'a' * 64]) {
        expect(parse(validPack()..['id'] = id).id, id);
      }
    });

    test('refuses an id that could name another directory or differs only by case', () {
      for (final id in ['../x', 'Karenni', '-a', 'a/b', 'a.b', '', 'a' * 65, 'a b']) {
        expect(() => parse(validPack()..['id'] = id), throwsA(isA<LanguagePackException>()), reason: id);
      }
    });
  });

  group('version', () {
    test('is required, and at most 64 characters', () {
      expect(() => parse(validPack()..remove('version')), refusedSaying('version'));
      expect(parse(validPack()..['version'] = 'v' * 64).version, 'v' * 64);
      expect(() => parse(validPack()..['version'] = 'v' * 65), refusedSaying('version'));
    });
  });

  group('files', () {
    void expectPathRefused(String path) {
      final json = validPack();
      (json['files'] as List).add(listed(path));
      expect(() => parse(json), refusedSaying(path), reason: path);
    }

    test('refuses a path that leaves the pack, is absolute, has upper case, or is the manifest', () {
      for (final path in [
        '../x.ttf',
        'fonts/../x.ttf',
        '/fonts/x.ttf',
        'Fonts/x.ttf',
        'fonts/X.ttf',
        'pack.json',
        'fonts//x.ttf',
        '.hidden',
        'fonts/',
        'fonts\\x.ttf',
        'fonts/x y.ttf',
      ]) {
        expectPathRefused(path);
      }
    });

    test('refuses a path listed twice', () {
      final json = validPack();
      (json['files'] as List).add(listed('fonts/demo-ofl.txt'));
      expect(() => parse(json), refusedSaying('fonts/demo-ofl.txt'));
    });

    test('refuses a file without a positive size or a well-formed checksum', () {
      expectRejected((json) => (json['files'] as List).first['bytes'] = 0, 'empty file');
      expectRejected((json) => (json['files'] as List).first['sha256'] = 'abc', 'malformed checksum');
      expectRejected((json) => (json['files'] as List).first.remove('path'), 'no path');
    });

    test('refuses files that together exceed the size limit', () {
      final json = validPack();
      (json['files'] as List).first['bytes'] = packFilesLimit;
      expect(() => parse(json), refusedSaying('MiB'));
    });

    test('refuses files whose sizes would wrap around when added up', () {
      final json = validPack();
      for (final file in (json['files'] as List).take(4)) {
        file['bytes'] = 1 << 62;
      }
      expect(() => parse(json), refusedSaying('MiB'));
    });

    test('refuses a font, font licence, consent recording or picture that is not listed', () {
      Map<String, dynamic> script(Map<String, dynamic> json) => (json['scripts'] as List).first as Map<String, dynamic>;
      final unlisted = {
        'font file': (Map<String, dynamic> json) =>
            (script(json)['font'] as Map)['files'] = ['fonts/demo-regular.ttf', 'fonts/other.ttf'],
        'font licence': (Map<String, dynamic> json) => (script(json)['font'] as Map)['licence'] = 'fonts/other.txt',
        'consent audio': (Map<String, dynamic> json) =>
            (((json['consent_explanation'] as Map)['languages'] as Map)['kyu'] as Map)['audio'] = 'consent/other.m4a',
        'picture': (Map<String, dynamic> json) =>
            ((json['prompts'] as List).first['picture'] as Map)['file'] = 'pictures/other.png',
      };
      for (final MapEntry(key: what, value: spoil) in unlisted.entries) {
        final json = validPack();
        spoil(json);
        expect(() => parse(json), refusedSaying('other'), reason: what);
      }
    });

    test('a font needs at least one file and a licence', () {
      Map<String, dynamic> font(Map<String, dynamic> json) =>
          ((json['scripts'] as List).first as Map)['font'] as Map<String, dynamic>;
      expectRejected((json) => font(json)['files'] = [], 'no font files');
      expectRejected((json) => font(json).remove('licence'), 'no licence');
      expectRejected((json) => font(json).remove('name'), 'no name');
      expectRejected((json) => (json['scripts'] as List).first['font'] = 'NotoSansKayahLi', 'a family name');
    });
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

  group('pictures', () {
    test('reads a pack picture with its source and credit, and a library picture by name', () {
      final pack = parse(validPack());
      final own = pack.prompts.first.picture! as FilePicture;
      expect(own.path, 'pictures/stethoscope.png');
      expect(own.source, 'openmoji');
      expect(own.credit, 'Stethoscope by OpenMoji');
      expect(describe(pack.prompts[1].picture), 'library:school.jpg');
      expect(pack.prompts.last.picture, isNull);
    });

    test('lists only the sources the pack\'s own pictures come from', () {
      final pack = parse(validPack());
      expect(pack.pictureSources.map((source) => source.name), ['OpenMoji']);
      expect(pack.pictureSources.single.attribution, 'Emoji designed by OpenMoji. License: CC BY-SA 4.0');
      expect(pack.pictureSources.single.licence, 'CC-BY-SA-4.0');
    });

    test('a picture is either from the library or a pack file, never both or neither', () {
      Map<String, dynamic> picture(Map<String, dynamic> json) =>
          (json['prompts'] as List).first['picture'] as Map<String, dynamic>;
      expectRejected((json) => picture(json)['library'] = 'school.jpg', 'both');
      expectRejected((json) => picture(json).remove('file'), 'neither');
    });

    test('a pack picture needs a credit and a listed source', () {
      Map<String, dynamic> picture(Map<String, dynamic> json) =>
          (json['prompts'] as List).first['picture'] as Map<String, dynamic>;
      final json = validPack();
      picture(json).remove('credit');
      expect(() => parse(json), refusedSaying('credit'));
      expectRejected((json) => picture(json).remove('source'), 'no source');
      expectRejected((json) => picture(json)['source'] = 'unlisted', 'unlisted source');
    });

    test('a library picture is a plain file name', () {
      for (final name in ['../school.jpg', 'photos/school.jpg', 'School.jpg', '']) {
        final json = validPack();
        ((json['prompts'] as List)[1]['picture'] as Map)['library'] = name;
        expect(() => parse(json), throwsA(isA<LanguagePackException>()), reason: name);
      }
    });

    test('accepts library pictures the app has, and names a missing one with its prompt', () {
      final pack = parse(validPack());
      pack.requireLibrary({'school.jpg'});
      expect(
        () => pack.requireLibrary({'clock.jpg'}),
        throwsA(
          isA<LanguagePackException>().having(
            (error) => error.message,
            'message',
            allOf(contains('where-school'), contains('school.jpg')),
          ),
        ),
      );
    });
  });

  Map<String, dynamic> packWithBadges() => validPack()
    ..['badges'] = [
      {'file': 'pictures/stethoscope.png', 'source': 'rlp', 'credit': 'Drum by the community'},
      {'library': 'rice.jpg'},
    ];

  test('gives each milestone the pack\'s badges in turn, and none when it lists none', () {
    final pack = parse(packWithBadges());
    expect(pack.badgeSymbols(3).map(describe), [
      'file:pictures/stethoscope.png',
      'library:rice.jpg',
      'file:pictures/stethoscope.png',
    ]);
    expect((pack.badgeSymbols(1).single! as FilePicture).credit, 'Drum by the community');
    expect(parse(validPack()).badgeSymbols(2), [null, null]);
  });

  test('gives the last milestone the completion badge when the pack has one', () {
    final json = packWithBadges()..['completion_badge'] = {'library': 'pole.jpg'};
    final pack = parse(json);
    expect(pack.badgeSymbols(3).map(describe), [
      'file:pictures/stethoscope.png',
      'library:rice.jpg',
      'library:pole.jpg',
    ]);
    expect(pack.badgeSymbols(0), isEmpty);
    final onlyCompletion = validPack()..['completion_badge'] = {'library': 'pole.jpg'};
    expect(parse(onlyCompletion).badgeSymbols(2).map(describe), [null, 'library:pole.jpg']);
  });

  test('checks the completion badge like the others', () {
    final json = validPack()
      ..['completion_badge'] = {'file': 'pictures/stethoscope.png', 'source': 'nowhere', 'credit': 'Pole'};
    expect(() => parse(json), refusedSaying('Completion badge'));
    (json['completion_badge'] as Map)['source'] = 'rlp';
    expect(parse(json).pictureSources.map((source) => source.id), ['openmoji', 'rlp']);
    json['completion_badge'] = {'library': 'pole.jpg'};
    expect(
      () => parse(json).requireLibrary({'school.jpg'}),
      refusedSaying('Completion badge names missing library picture pole.jpg'),
    );
  });

  test('credits the sources badges come from', () {
    expect(parse(packWithBadges()).pictureSources.map((source) => source.id), ['openmoji', 'rlp']);
  });

  test('rejects a badge from an unlisted source', () {
    final json = packWithBadges();
    ((json['badges'] as List).first as Map)['source'] = 'nowhere';
    expect(() => parse(json), refusedSaying('nowhere'));
  });

  test('rejects a badge that is not in the library', () {
    final pack = parse(packWithBadges());
    pack.requireLibrary({'school.jpg', 'rice.jpg'});
    expect(() => pack.requireLibrary({'school.jpg'}), refusedSaying('rice.jpg'));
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
    expect(() => parse(json), refusedSaying('need-doctor'));
  });

  test('rejects malformed packs', () {
    expect(() => LanguagePack.parse('not json'), throwsA(isA<LanguagePackException>()));
    expect(() => LanguagePack.parse('[]'), throwsA(isA<LanguagePackException>()));
    expectRejected((json) => json.remove('id'), 'missing id');
    expectRejected((json) => json.remove('files'), 'missing files');
    expectRejected((json) => json['languages'] = [], 'no languages');
    expectRejected((json) => json['scripts'] = [], 'no scripts');
    expectRejected((json) => (json['prompts'] as List).first['topic'] = 'sport', 'unknown topic');
    expectRejected((json) => json['topics'] = [], 'no topics');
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
    test('reads its version, English and each language\'s text and recording', () {
      final explanation = parse(validPack()).consentExplanation;
      expect(explanation.version, 'demo-1');
      expect(explanation.placeholder, isFalse);
      expect(explanation.english, 'A made-up explanation of who keeps the recordings.');
      expect(explanation.languages.keys, ['kyu', 'eky']);
      expect(explanation.languages['eky']!.text, 'Made-up Eastern Kayah explanation');
      expect(explanation.languages['kyu']!.audio, 'consent/kyu.m4a');
      expect(explanation.audio, ['consent/kyu.m4a', 'consent/eky.m4a']);
    });

    test('a pack without one is rejected, saying so', () {
      expect(() => parse(validPack()..remove('consent_explanation')), refusedSaying('consent_explanation'));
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
        (json) => (explanation(json)['languages'] as Map)['abc'] = {'text': 'x', 'audio': 'consent/kyu.m4a'},
        'a language the pack does not declare',
      );
      expectRejected(
        (json) => (explanation(json)['languages'] as Map)['kyu'] = {
          'text': 'x',
          'audio': {'file': 'consent/kyu.m4a', 'bytes': 1, 'sha256': '0' * 64},
        },
        'audio given as an object, not a listed path',
      );
    });
  });

  group('Karenni pack', () {
    late LanguagePack pack;

    setUpAll(() => pack = karenniPack());

    test('names only pictures in the app\'s library, and has no pictures of its own', () {
      pack.requireLibrary(pictureLibrary().names);
      expect(pack.prompts.where((prompt) => prompt.picture is LibraryPicture), hasLength(greaterThanOrEqualTo(150)));
      expect(pack.pictureSources, isEmpty);
    });

    test('carries its Kayah Li font, regular and bold, with the font\'s licence', () {
      final font = pack.script('Kali').font!;
      expect(font.name, 'Noto Sans Kayah Li');
      expect(font.files, ['fonts/noto-sans-kayah-li-regular.ttf', 'fonts/noto-sans-kayah-li-bold.ttf']);
      expect(font.licence, 'fonts/noto-sans-kayah-li-ofl.txt');
      expect(pack.fontFamily('Kali'), 'karenni/Kali');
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

void expectRejected(void Function(Map<String, dynamic> json) spoil, String reason) {
  final json = validPack();
  spoil(json);
  expect(() => parse(json), throwsA(isA<LanguagePackException>()), reason: reason);
}
