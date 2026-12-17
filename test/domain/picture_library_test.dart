import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/picture_library.dart';

import '../support/packs.dart';

Map<String, dynamic> validLibrary() => {
  'source': {
    'name': 'Made-up Photos',
    'url': 'https://photos.example/',
    'licence': 'CC0-1.0',
    'attribution': 'Photos from a made-up collection',
  },
  'credits': [
    {'file': 'clock.jpg', 'credit': '"Clock.jpg" by A. Maker, CC0'},
    {'file': 'rice.jpg', 'credit': '"Rice.jpg" by B. Grower, CC BY 4.0'},
  ],
};

void main() {
  test('reads the library\'s source and each picture\'s credit, in order', () {
    final library = PictureLibrary.parse(jsonEncode(validLibrary()));
    expect(library.source.name, 'Made-up Photos');
    expect(library.source.licence, 'CC0-1.0');
    expect(library.source.attribution, 'Photos from a made-up collection');
    expect(library.names, {'clock.jpg', 'rice.jpg'});
    expect(library.credits.keys, ['clock.jpg', 'rice.jpg']);
    expect(library.credits['rice.jpg'], '"Rice.jpg" by B. Grower, CC BY 4.0');
    expect(library.assetOf('clock.jpg'), 'assets/pictures/photos/clock.jpg');
  });

  test('refuses a picture credited twice or without a credit', () {
    final twice = validLibrary();
    (twice['credits'] as List).add({'file': 'clock.jpg', 'credit': 'Again'});
    expect(() => PictureLibrary.parse(jsonEncode(twice)), throwsFormatException);
    final uncredited = validLibrary();
    ((uncredited['credits'] as List).first as Map).remove('credit');
    expect(() => PictureLibrary.parse(jsonEncode(uncredited)), throwsFormatException);
  });

  group('bundled library', () {
    final library = pictureLibrary();

    test('credits every photo in the library exactly once, and nothing else', () {
      final photos = {
        for (final file in Directory(PictureLibrary.directory).listSync().whereType<File>())
          file.uri.pathSegments.last,
      }..remove('credits.json');
      expect(library.names, photos);
      expect(library.credits.length, photos.length);
      expect(photos, hasLength(greaterThanOrEqualTo(150)));
    });

    test('credits every CC BY picture with its title, a named author, its licence and its page', () {
      final credit = RegExp(r'^"[^"]+" by (.+), CC BY \d\.\d, https://commons\.wikimedia\.org/wiki/File:\S+$');
      final uncredited = [
        for (final MapEntry(key: name, value: text) in library.credits.entries)
          if (text.contains('CC BY'))
            if (credit.firstMatch(text)?.group(1) case final author
                when author == null || author.contains('Unknown') || author.contains('(talk'))
              name,
      ];
      expect(uncredited, isEmpty);
    });

    test('comes from Wikimedia Commons', () {
      expect(library.source.name, 'Wikimedia Commons');
      expect(library.source.url, 'https://commons.wikimedia.org/');
    });
  });
}
