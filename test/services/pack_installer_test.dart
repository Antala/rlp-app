import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/installed_packs.dart';
import 'package:rlp_app/domain/join_code.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/services/pack_installer.dart';

import '../support/pack_server.dart';
import '../support/packs.dart';

void main() {
  late Directory root;
  late Directory packs;
  late Directory served;
  late PackServer server;
  late Set<String> library;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('installer');
    packs = Directory('${root.path}/packs');
    final source = installKarenni(Directory('${root.path}/served'));
    File('${source.path}/$sourceFileName').deleteSync();
    served = source;
    server = await PackServer.start(served);
    library = pictureLibrary().names;
  });

  tearDown(() async {
    await server.stop();
    await root.delete(recursive: true);
  });

  PackInstaller installer({bool allowLocalServer = true}) =>
      PackInstaller(packs, library: library, allowLocalServer: allowLocalServer);

  /// What `packs/` holds, staging directories included.
  List<String> held() => packs.existsSync()
      ? [for (final entry in packs.listSync()) entry.uri.pathSegments.lastWhere((part) => part.isNotEmpty)]
      : [];

  void editServedPack(void Function(Map<String, dynamic> json) edit) {
    final file = File('${served.path}/pack.json');
    final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    edit(json);
    file.writeAsStringSync(jsonEncode(json));
  }

  test('installs from a link, and the pack opens with the server gone', () async {
    final installed = await installer().install(server.url);
    expect(installed.pack.id, 'karenni');
    expect(installed.source, server.url);
    await server.stop();

    final loaded = await loadInstalledPacks(packs, library: library);

    expect(loaded.single.pack.version, karenniPack().version);
    expect(loaded.single.source, server.url);
    expect(held(), ['karenni']);
    expect(server.requested.first, 'pack.json');
    expect(server.requested, containsAll(['fonts/noto-sans-kayah-li-regular.ttf', 'fonts/noto-sans-kayah-li-ofl.txt']));
  });

  group('keeps nothing of a pack that fails', () {
    const font = 'fonts/noto-sans-kayah-li-bold.ttf';
    late List<int> fontBytes;

    setUp(() => fontBytes = File('${served.path}/$font').readAsBytesSync());

    Future<void> expectRefused(Matcher error) async {
      await expectLater(installer().install(server.url), throwsA(error));
      expect(held(), isEmpty);
    }

    test('a file longer than listed', () async {
      server.replies[font] = replyBytes([...fontBytes, 0]);
      await expectRefused(isA<PackFileRefusedException>().having((error) => error.path, 'path', font));
    });

    test('a file shorter than listed', () async {
      server.replies[font] = replyBytes(fontBytes.sublist(1));
      await expectRefused(isA<PackFileRefusedException>());
    });

    test('a file that does not match its checksum', () async {
      server.replies[font] = replyBytes([...fontBytes]..[200] ^= 0xff);
      await expectRefused(isA<PackFileRefusedException>().having((error) => error.path, 'path', font));
    });

    test('a connection dropped part-way through a file', () async {
      server.replies[font] = dropAfterHalf(fontBytes);
      await expectRefused(isA<IOException>());
    });

    test('a server that stops sending part-way through a file', () async {
      server.replies[font] = stallAfterHalf(fontBytes);
      await expectLater(
        PackInstaller(
          packs,
          library: library,
          allowLocalServer: true,
          silenceLimit: const Duration(milliseconds: 200),
        ).install(server.url),
        throwsA(isA<TimeoutException>()),
      );
      expect(held(), isEmpty);
    });

    test('a file the server does not have', () async {
      server.replies[font] = replyStatus(HttpStatus.notFound);
      await expectRefused(isA<PackUnavailableException>().having((error) => error.status, 'status', 404));
    });

    test('no pack at the address', () async {
      server.replies['pack.json'] = replyStatus(HttpStatus.notFound);
      await expectRefused(isA<PackUnavailableException>());
    });

    test('a pack.json that is not a pack', () async {
      server.replies['pack.json'] = replyBytes(utf8.encode('<html>Not here</html>'));
      await expectRefused(isA<LanguagePackException>());
    });

    test('a pack.json that is not valid UTF-8', () async {
      final text = File('${served.path}/pack.json').readAsStringSync();
      final at = text.indexOf('"Karenni"') + 1;
      final bytes = [...utf8.encode(text.substring(0, at)), 0xff, ...utf8.encode(text.substring(at))];
      server.replies['pack.json'] = replyBytes(bytes);
      await expectRefused(isA<LanguagePackException>());
    });

    test('a pack.json over the size limit', () async {
      server.replies['pack.json'] = replyBytes(List.filled(packManifestLimit + 1, 0x20));
      await expectRefused(isA<PackFileRefusedException>().having((error) => error.path, 'path', 'pack.json'));
    });

    test('a pack naming a picture the app does not have', () async {
      editServedPack(
        (json) => ((json['prompts'] as List).firstWhere((p) => p['picture'] != null) as Map)['picture'] = {
          'library': 'not-in-the-app.jpg',
        },
      );
      await expectRefused(
        isA<LanguagePackException>().having((error) => error.message, 'message', contains('not-in-the-app.jpg')),
      );
      expect(server.requested, ['pack.json']);
    });

    test('a newer format, refused as needing a newer app before anything else is read', () async {
      server.replies['pack.json'] = replyBytes(utf8.encode(jsonEncode({'format': 2, 'id': 'whatever'})));
      await expectRefused(isA<PackFormatTooNewException>());
      expect(server.requested, ['pack.json']);
    });
  });

  test('installs a pack that lists a file of the name the installer keeps its address in', () async {
    final listed = File('${served.path}/source.json')..writeAsStringSync('{"note": "made up"}');
    final bytes = listed.readAsBytesSync();
    editServedPack(
      (json) => (json['files'] as List).add({
        'path': 'source.json',
        'bytes': bytes.length,
        'sha256': sha256.convert(bytes).toString(),
      }),
    );

    await installer().install(server.url);
    final loaded = await loadInstalledPacks(packs, library: library);

    expect(loaded.single.source, server.url);
    expect(File('${loaded.single.directory.path}/source.json').readAsStringSync(), '{"note": "made up"}');
  });

  test('refuses a redirect, for the pack and for a file', () async {
    server.replies['pack.json'] = redirectTo(Uri.parse('https://elsewhere.example/pack.json'));
    await expectLater(installer().install(server.url), throwsA(isA<PackMovedException>()));

    server.replies
      ..remove('pack.json')
      ..['fonts/noto-sans-kayah-li-ofl.txt'] = redirectTo(server.url.resolve('fonts/noto-sans-kayah-li-bold.ttf'));
    await expectLater(installer().install(server.url), throwsA(isA<PackMovedException>()));
    expect(held(), isEmpty);
  });

  test('uses https only, except to this computer when allowed', () async {
    await expectLater(installer().install(Uri.parse('http://example.org/pack.json')), throwsFormatException);
    await expectLater(installer(allowLocalServer: false).install(server.url), throwsFormatException);
    expect(server.requested, isEmpty);

    expect((await installer().install(server.url)).pack.id, 'karenni');
  });

  test('reads a pack address from text, https or this computer when allowed', () {
    expect(
      parsePackAddress(' https://packs.example/v1/pack/pack.json\n'),
      Uri.parse('https://packs.example/v1/pack/pack.json'),
    );
    expect(() => parsePackAddress('http://packs.example/pack.json'), throwsFormatException);
    expect(() => parsePackAddress('http://localhost:8080/v1/pack/pack.json'), throwsFormatException);
    expect(parsePackAddress('http://localhost:8080/v1/pack/pack.json', allowLocalServer: true).host, 'localhost');
    for (final text in ['', 'karenni', 'https://user@packs.example/pack.json', 'https:///pack.json', 'ftp://x/y']) {
      expect(() => parsePackAddress(text), throwsFormatException, reason: text);
    }
  });

  test('refuses a pack already installed, saying from where, and leaves it as it was', () async {
    final first = await installer().install(server.url);
    final elsewhere = await PackServer.start(served);
    addTearDown(elsewhere.stop);

    await expectLater(
      installer().install(elsewhere.url),
      throwsA(isA<PackAlreadyInstalledException>().having((error) => error.installed.source, 'source', first.source)),
    );
    await expectLater(installer().install(server.url), throwsA(isA<PackAlreadyInstalledException>()));
    expect(held(), ['karenni']);
    expect((await loadInstalledPacks(packs, library: library)).single.source, server.url);
  });

  test('replaces an installed pack that no longer opens, from the address it came from', () async {
    final broken = installKarenni(packs, source: server.url);
    File('${broken.path}/fonts/noto-sans-kayah-li-ofl.txt').writeAsStringSync('changed');

    await installer().install(server.url);

    expect((await loadInstalledPacks(packs, library: library)).single.source, server.url);
  });

  group('refuses to replace an installed pack that no longer opens, and leaves it as it was,', () {
    const licence = 'fonts/noto-sans-kayah-li-ofl.txt';

    Future<void> expectRefused(Directory broken) async {
      await expectLater(
        installer().install(server.url),
        throwsA(isA<PackInstalledElsewhereException>().having((error) => error.pack.id, 'id', 'karenni')),
      );
      expect(File('${broken.path}/$licence').readAsStringSync(), 'changed');
      expect(held(), ['karenni']);
    }

    test('when it came from another address', () async {
      final broken = installKarenni(packs, source: Uri.parse('https://elsewhere.example/pack.json'));
      File('${broken.path}/$licence').writeAsStringSync('changed');
      await expectRefused(broken);
    });

    test('when the address it came from cannot be read', () async {
      final broken = installKarenni(packs, source: server.url);
      File('${broken.path}/$licence').writeAsStringSync('changed');
      File('${broken.path}/$sourceFileName').writeAsStringSync('not json');
      await expectRefused(broken);

      File('${broken.path}/$sourceFileName').deleteSync();
      await expectRefused(broken);
    });
  });

  group('replace', () {
    const licence = 'fonts/noto-sans-kayah-li-ofl.txt';

    test('installs in place of a pack that no longer opens, from another address, dropping its update', () async {
      final broken = installKarenni(packs, source: Uri.parse('https://elsewhere.example/pack.json'));
      File('${broken.path}/$licence').writeAsStringSync('changed');
      installKarenni(Directory('${root.path}/update')).renameSync('${packs.path}/.next-karenni');

      final installed = await installer().replace(server.url, packId: 'karenni');

      expect(installed.source, server.url);
      expect((await loadInstalledPacks(packs, library: library)).single.source, server.url);
      expect(held(), ['karenni']);
    });

    test('installs in place of a pack that no longer opens whose address cannot be read', () async {
      final broken = installKarenni(packs, source: server.url);
      File('${broken.path}/$licence').writeAsStringSync('changed');
      File('${broken.path}/$sourceFileName').writeAsStringSync('not json');

      await installer().replace(server.url, packId: 'karenni');

      expect((await loadInstalledPacks(packs, library: library)).single.source, server.url);
    });

    test('refuses a pack other than the one it was asked to replace, and leaves both as they were', () async {
      final broken = installKarenni(packs, source: Uri.parse('https://elsewhere.example/pack.json'));
      File('${broken.path}/$licence').writeAsStringSync('changed');
      installKarenni(Directory('${root.path}/update')).renameSync('${packs.path}/.next-karenni');

      await expectLater(
        installer().replace(server.url, packId: 'other'),
        throwsA(isA<PackNotReplacedException>().having((error) => error.pack.id, 'id', 'karenni')),
      );
      expect(File('${broken.path}/$licence').readAsStringSync(), 'changed');
      expect(held()..sort(), ['.next-karenni', 'karenni']);
    });

    test('refuses a pack whose installed copy opens, and leaves it as it was', () async {
      final elsewhere = Uri.parse('https://elsewhere.example/pack.json');
      installKarenni(packs, source: elsewhere);

      await expectLater(
        installer().replace(server.url, packId: 'karenni'),
        throwsA(isA<PackAlreadyInstalledException>()),
      );
      expect((await loadInstalledPacks(packs, library: library)).single.source, elsewhere);
    });

    test('keeps the copy that no longer opens when the download fails', () async {
      final broken = installKarenni(packs, source: Uri.parse('https://elsewhere.example/pack.json'));
      File('${broken.path}/$licence').writeAsStringSync('changed');
      File('${served.path}/$licence').writeAsStringSync('not as listed');

      await expectLater(installer().replace(server.url, packId: 'karenni'), throwsA(isA<PackFileRefusedException>()));
      expect(File('${broken.path}/$licence').readAsStringSync(), 'changed');
      expect(held(), ['karenni']);
    });
  });

  test('finds the pack a server publishes at the address a join code gives', () {
    final code = JoinCode(server: Uri.parse('https://rlp.example/base'), code: 'A' * 26);
    expect(packAddressOf(code), Uri.parse('https://rlp.example/base/v1/pack/pack.json'));
  });

  group('the pack a server publishes', () {
    test('is read without installing anything', () async {
      final published = await installer().published(server.url);

      expect(published, (id: 'karenni', name: 'Karenni'));
      expect(server.requested, ['pack.json']);
      expect(held(), isEmpty);
    });

    test('is read from a newer format too, as only its id and name are needed', () async {
      server.replies['pack.json'] = replyBytes(utf8.encode(jsonEncode({'format': 2, 'id': 'other', 'name': 'Other'})));
      expect(await installer().published(server.url), (id: 'other', name: 'Other'));
    });

    test('is none when the server answers 404', () async {
      server.replies['pack.json'] = replyStatus(HttpStatus.notFound);
      expect(await installer().published(server.url), isNull);
    });

    test('is refused on another answer, a redirect, an oversized, malformed or silent reply, or plain http', () async {
      final refusals = <PackReply, Matcher>{
        replyStatus(HttpStatus.internalServerError): isA<PackUnavailableException>(),
        redirectTo(Uri.parse('https://elsewhere.example/pack.json')): isA<PackMovedException>(),
        replyBytes(List.filled(packManifestLimit + 1, 0x20)): isA<PackFileRefusedException>(),
        replyBytes(utf8.encode('{"id": "karenni"}')): isA<LanguagePackException>(),
        replyBytes([0x7b, 0xff, 0x7d]): isA<LanguagePackException>(),
        stallAfterHalf(utf8.encode('{"id": "karenni", "name": "Karenni"}')): isA<TimeoutException>(),
      };
      final quick = PackInstaller(
        packs,
        library: library,
        allowLocalServer: true,
        silenceLimit: const Duration(milliseconds: 200),
      );
      for (final MapEntry(key: reply, value: error) in refusals.entries) {
        server.replies['pack.json'] = reply;
        await expectLater(quick.published(server.url), throwsA(error));
      }
      await expectLater(installer(allowLocalServer: false).published(server.url), throwsFormatException);
    });
  });

  test("leaves another download's staging alone", () async {
    final other = File('${packs.path}/.staging-0a1b2c3d/pack.json')..createSync(recursive: true);

    await installer().install(server.url);

    expect(other.existsSync(), isTrue);
    expect(held()..sort(), ['.staging-0a1b2c3d', 'karenni']);
  });
}
