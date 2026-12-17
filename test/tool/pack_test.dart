import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/language_pack.dart';

import '../../tool/pack.dart';
import '../support/packs.dart';

void main() {
  late Directory root;

  setUp(() async => root = await Directory.systemTemp.createTemp('pack'));

  tearDown(() => root.delete(recursive: true));

  test('zips pack.json at the root and every file it lists, and nothing else', () async {
    final zip = File('${root.path}/karenni.zip');

    await writePackZip(karenniDirectory, zip);

    final archive = ZipDecoder().decodeBytes(zip.readAsBytesSync());
    final pack = karenniPack();
    expect(archive.files.map((file) => file.name).toSet(), {'pack.json', for (final file in pack.files) file.path});
    for (final file in pack.files) {
      final entry = archive.findFile(file.path)!;
      expect(entry.content, File('${karenniDirectory.path}/${file.path}').readAsBytesSync(), reason: file.path);
    }
    expect(karenniDirectory.listSync().map((entry) => entry.uri.pathSegments.last), contains('README.md'));
  });

  test('refuses a pack whose files do not match their listing, writing no zip', () async {
    final source = installKarenni(root);
    File('${source.path}/fonts/noto-sans-kayah-li-ofl.txt').writeAsStringSync('changed');
    final zip = File('${root.path}/karenni.zip');

    await expectLater(writePackZip(source, zip), throwsA(isA<LanguagePackException>()));
    expect(zip.existsSync(), isFalse);
  });
}
