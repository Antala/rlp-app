import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/backend_link.dart';
import 'package:rlp_app/data/installed_packs.dart';
import 'package:rlp_app/domain/join_code.dart';
import 'package:rlp_app/services/pack_installer.dart';

import '../support/fakes.dart';
import '../support/pack_server.dart';
import '../support/packs.dart';

/// The address of Karenni's `pack.json` on a running rlp-backend, which `make test-app` there passes.
const packUrl = String.fromEnvironment('RLP_PACK_URL');

/// The address of the rlp-docs starter pack's `pack.json`, served by `make test-app` when given rlp-docs.
const starterPackUrl = String.fromEnvironment('RLP_STARTER_PACK_URL');

/// A join code issued by a running rlp-backend that serves Karenni, which `make test-app` there passes.
const joinCodeText = String.fromEnvironment('RLP_JOIN_CODE');

void main() {
  late Directory packs;

  setUp(() async => packs = await Directory.systemTemp.createTemp('backend-packs'));

  tearDown(() => packs.delete(recursive: true));

  Future<InstalledPack> installAndOpen(String url) async {
    final library = pictureLibrary().names;
    await withRealHttp(() => PackInstaller(packs, library: library, allowLocalServer: true).install(Uri.parse(url)));
    return (await loadInstalledPacks(packs, library: library)).single;
  }

  test('installs Karenni from the backend, and it opens with the font it carries', () async {
    final installed = await installAndOpen(packUrl);

    final source = karenniPack();
    expect(installed.pack.id, source.id);
    expect(installed.pack.version, source.version);
    expect(installed.source, Uri.parse(packUrl));
    final registered = <String, List<Uint8List>>{};
    await PackFonts(register: (family, files) async => registered[family] = files).load(installed);
    expect(registered.keys, ['karenni/Kali']);
    expect(
      registered['karenni/Kali']!.first,
      File('${karenniDirectory.path}/fonts/noto-sans-kayah-li-regular.ttf').readAsBytesSync(),
    );
  }, skip: packUrl.isEmpty ? 'needs --dart-define=RLP_PACK_URL, as make test-app in rlp-backend passes' : false);

  test(
    'installs the starter pack the backend accepted',
    () async {
      final installed = await installAndOpen(starterPackUrl);

      expect(installed.pack.id, 'my-language');
      expect(installed.pack.prompts, isNotEmpty);
    },
    skip: starterPackUrl.isEmpty
        ? 'needs --dart-define=RLP_STARTER_PACK_URL, as make test-app in rlp-backend passes with rlp-docs'
        : false,
  );

  test('joins a backend from its join code under the pack it serves', () async {
    final code = JoinCode.parse(joinCodeText, allowLocalServer: true);
    final installed = await installAndOpen('${packAddressOf(code)}');
    final link = await BackendLink.open(MemorySecretStore(), packId: installed.pack.id);
    addTearDown(link.dispose);

    await withRealHttp(() => link.join(code));

    expect(installed.pack.id, karenniPack().id);
    expect(link.status.value, LinkStatus.joined);
    expect(link.server, code.server);
  }, skip: joinCodeText.isEmpty ? 'needs --dart-define=RLP_JOIN_CODE, as make test-app in rlp-backend passes' : false);

  test('reads which pack a backend publishes from its join code, as the Server section does before joining', () async {
    final code = JoinCode.parse(joinCodeText, allowLocalServer: true);
    final installer = PackInstaller(packs, library: pictureLibrary().names, allowLocalServer: true);

    final published = await withRealHttp(() => installer.published(packAddressOf(code)));

    expect(published, (id: karenniPack().id, name: karenniPack().name));
  }, skip: joinCodeText.isEmpty ? 'needs --dart-define=RLP_JOIN_CODE, as make test-app in rlp-backend passes' : false);
}
