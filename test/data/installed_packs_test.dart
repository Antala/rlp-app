import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/installed_packs.dart';
import 'package:rlp_app/domain/language_pack.dart';

import '../support/packs.dart';

void main() {
  late Directory packs;
  late Set<String> library;

  setUp(() async {
    packs = await Directory.systemTemp.createTemp('packs');
    library = pictureLibrary().names;
  });

  tearDown(() => packs.delete(recursive: true));

  test('the Karenni source directory holds every file its manifest lists, matching', () async {
    await requireFilesMatch(karenniDirectory, karenniPack());
  });

  test('loads an installed pack with the address it came from', () async {
    installKarenni(packs);

    final installed = await loadInstalledPacks(packs, library: library);

    expect(installed.single.pack.id, 'karenni');
    expect(installed.single.source, karenniSource);
    expect(installed.single.fileOf('fonts/noto-sans-kayah-li-bold.ttf').existsSync(), isTrue);
  });

  test('loads none when nothing is installed, or no packs directory exists yet', () async {
    expect(await loadInstalledPacks(packs, library: library), isEmpty);
    expect(await loadInstalledPacks(Directory('${packs.path}/missing'), library: library), isEmpty);
  });

  test('a font changed after install leaves the pack out, and keeps its files', () async {
    final directory = installKarenni(packs);
    final font = File('${directory.path}/fonts/noto-sans-kayah-li-regular.ttf');
    final bytes = font.readAsBytesSync()..[100] ^= 0xff;
    font.writeAsBytesSync(bytes);

    expect(await loadInstalledPacks(packs, library: library), isEmpty);
    await expectLater(
      openInstalledPack(directory, library: library),
      throwsA(
        isA<LanguagePackException>().having(
          (error) => error.message,
          'message',
          contains('fonts/noto-sans-kayah-li-regular.ttf'),
        ),
      ),
    );
    expect(font.readAsBytesSync(), bytes);
  });

  test('a missing file leaves the pack out', () async {
    final directory = installKarenni(packs);
    File('${directory.path}/fonts/noto-sans-kayah-li-ofl.txt').deleteSync();

    expect(await loadInstalledPacks(packs, library: library), isEmpty);
  });

  test('names a library picture the app does not have', () async {
    final directory = installKarenni(packs);

    await expectLater(
      openInstalledPack(directory, library: library.difference({'clock.jpg'})),
      throwsA(isA<LanguagePackException>().having((error) => error.message, 'message', contains('clock.jpg'))),
    );
  });

  test('a pack in a directory not named by its id is left out', () async {
    installKarenni(packs).renameSync('${packs.path}/other');

    expect(await loadInstalledPacks(packs, library: library), isEmpty);
  });

  test('a pack without the address it came from is left out', () async {
    File('${installKarenni(packs).path}/$sourceFileName').deleteSync();

    expect(await loadInstalledPacks(packs, library: library), isEmpty);
  });

  test('an unfinished install is not a pack', () async {
    installKarenni(packs).renameSync('${packs.path}/.staging-0a1b2c');

    expect(await loadInstalledPacks(packs, library: library), isEmpty);
  });

  test('loads each script font from the pack under the pack\'s own family, once', () async {
    final registered = <String, List<Uint8List>>{};
    final fonts = PackFonts(register: (family, files) async => registered[family] = files);

    await fonts.load(karenniInstalled());
    await fonts.load(karenniInstalled());

    expect(registered.keys, ['karenni/Kali']);
    expect(registered['karenni/Kali'], [
      File('packs/karenni/fonts/noto-sans-kayah-li-regular.ttf').readAsBytesSync(),
      File('packs/karenni/fonts/noto-sans-kayah-li-bold.ttf').readAsBytesSync(),
    ]);
  });

  test('a font that fails to load is tried again next time', () async {
    var calls = 0;
    final fonts = PackFonts(
      register: (family, files) async {
        calls++;
        if (calls == 1) throw StateError('not now');
      },
    );

    await expectLater(fonts.load(karenniInstalled()), throwsStateError);
    await fonts.load(karenniInstalled());

    expect(calls, 2);
  });

  test('reads the address a pack came from', () async {
    final directory = installKarenni(packs, source: Uri.parse('https://other.example/v1/pack/pack.json'));
    final installed = await openInstalledPack(directory, library: library);
    expect(installed.source.host, 'other.example');
    expect(jsonDecode(File('${directory.path}/$sourceFileName').readAsStringSync()), isA<Map>());
  });
}
