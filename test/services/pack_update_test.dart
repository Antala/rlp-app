import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/collection_store.dart';
import 'package:rlp_app/data/export.dart';
import 'package:rlp_app/data/installed_packs.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/speaker.dart';
import 'package:rlp_app/services/pack_installer.dart';

import '../support/pack_server.dart';
import '../support/packs.dart';
import '../support/wav_fixture.dart';

void main() {
  late Directory root;
  late Directory packs;
  late Directory served;
  late PackServer server;
  late Set<String> library;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('update');
    packs = Directory('${root.path}/packs');
    served = installKarenni(Directory('${root.path}/served'));
    File('${served.path}/$sourceFileName').deleteSync();
    server = await PackServer.start(served);
    library = pictureLibrary().names;
  });

  tearDown(() async {
    await server.stop();
    await root.delete(recursive: true);
  });

  PackInstaller installer() => PackInstaller(packs, library: library, allowLocalServer: true);

  /// What `packs/` holds, hidden directories included.
  List<String> held() =>
      [for (final entry in packs.listSync()) entry.uri.pathSegments.lastWhere((part) => part.isNotEmpty)]..sort();

  void editPack(Directory directory, void Function(Map<String, dynamic> json) edit) {
    final file = File('${directory.path}/pack.json');
    final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    edit(json);
    file.writeAsStringSync(jsonEncode(json));
  }

  void serveVersion(String version) => editPack(served, (json) => json['version'] = version);

  Future<String> loadedVersion() async => (await loadInstalledPacks(packs, library: library)).single.pack.version;

  group('checking for an update', () {
    late InstalledPack installed;

    setUp(() async => installed = await installer().install(server.url));

    test('downloads a new version from the address the pack came from, beside the one in use', () async {
      serveVersion('2026-12-20');
      server.requested.clear();

      final next = await installer().update(installed);

      expect(next?.version, '2026-12-20');
      expect(held(), ['.next-karenni', 'karenni']);
      expect(jsonDecode(File('${packs.path}/.next-karenni/pack.json').readAsStringSync())['version'], '2026-12-20');
      expect(await readPackSource(Directory('${packs.path}/.next-karenni')), server.url);
      expect(await loadedVersion(), karenniPack().version);
      expect(server.requested, containsAll(['pack.json', 'fonts/noto-sans-kayah-li-regular.ttf']));
    });

    test('does nothing when the version is the same', () async {
      server.requested.clear();

      expect(await installer().update(installed), isNull);
      expect(server.requested, ['pack.json']);
      expect(held(), ['karenni']);
    });

    test('does nothing when the address serves another pack', () async {
      editPack(
        served,
        (json) => json
          ..['id'] = 'other'
          ..['version'] = '2026-12-20',
      );

      expect(await installer().update(installed), isNull);
      expect(held(), ['karenni']);
    });

    test('does nothing when the pack is in a format newer than the app reads', () async {
      server.replies['pack.json'] = replyBytes(
        utf8.encode(jsonEncode({'format': 2, 'id': 'karenni', 'version': '2026-12-20'})),
      );

      expect(await installer().update(installed), isNull);
      expect(held(), ['karenni']);
    });

    test('does nothing when the server cannot be reached or has no pack', () async {
      server.replies['pack.json'] = replyStatus(HttpStatus.serviceUnavailable);
      expect(await installer().update(installed), isNull);

      await server.stop();
      expect(await installer().update(installed), isNull);
      expect(held(), ['karenni']);
    });

    test('ignores a redirect from the address the pack came from, even to the same pack', () async {
      final elsewhere = await PackServer.start(served);
      addTearDown(elsewhere.stop);
      serveVersion('2026-12-20');
      server.replies['pack.json'] = redirectTo(elsewhere.url);

      expect(await installer().update(installed), isNull);
      expect(elsewhere.requested, isEmpty);
      expect(held(), ['karenni']);
      expect(await applyPackUpdates(packs, library: library), isEmpty);
      expect(await loadedVersion(), karenniPack().version);
    });

    test('ignores a newer version from another address, offered as a new install', () async {
      final elsewhere = await PackServer.start(served);
      addTearDown(elsewhere.stop);
      serveVersion('2026-12-20');

      await expectLater(installer().install(elsewhere.url), throwsA(isA<PackAlreadyInstalledException>()));
      expect(await installer().update(installed), isNotNull);
      expect(elsewhere.requested, ['pack.json']);
      expect(await readPackSource(Directory('${packs.path}/.next-karenni')), server.url);
    });

    test('dropped part-way through a file leaves the old version working after a restart', () async {
      serveVersion('2026-12-20');
      const font = 'fonts/noto-sans-kayah-li-bold.ttf';
      server.replies[font] = dropAfterHalf(File('${served.path}/$font').readAsBytesSync());

      expect(await installer().update(installed), isNull);
      expect(await applyPackUpdates(packs, library: library), isEmpty);

      expect(held(), ['karenni']);
      expect(await loadedVersion(), karenniPack().version);
    });

    test('refuses an update whose file does not match, keeping nothing of it', () async {
      serveVersion('2026-12-20');
      const licence = 'fonts/noto-sans-kayah-li-ofl.txt';
      server.replies[licence] = replyBytes(File('${served.path}/$licence').readAsBytesSync()..[0] ^= 0xff);

      await expectLater(installer().update(installed), throwsA(isA<PackFileRefusedException>()));
      expect(held(), ['karenni']);
    });

    test('replaces an update downloaded before with a newer one', () async {
      serveVersion('2026-12-20');
      await installer().update(installed);
      serveVersion('2026-12-21');

      expect((await installer().update(installed))?.version, '2026-12-21');
      expect(held(), ['.next-karenni', 'karenni']);
    });

    test('checks every installed pack, carrying on past one that fails', () async {
      final second = installKarenni(Directory('${root.path}/other')).renameSync('${packs.path}/second');
      editPack(second, (json) => json['id'] = 'second');
      File('${second.path}/$sourceFileName').writeAsStringSync(jsonEncode({'url': '${server.base}/missing/pack.json'}));
      serveVersion('2026-12-20');

      final updated = await installer().updateInstalled();

      expect(updated.map((pack) => pack.id), ['karenni']);
      expect(held(), ['.next-karenni', 'karenni', 'second']);
    });

    test('a new version installs at the next start, with its name and version', () async {
      serveVersion('2026-12-20');
      await installer().update(installed);

      expect(await applyPackUpdates(packs, library: library), [(name: 'Karenni', version: '2026-12-20')]);

      expect(held(), ['karenni']);
      expect(await loadedVersion(), '2026-12-20');
      expect((await loadInstalledPacks(packs, library: library)).single.source, server.url);
    });
  });

  group('installing updates at start', () {
    /// A copy of the Karenni pack under [name] in `packs/`, at [version].
    Directory karenniAs(String name, String version) {
      final copy = installKarenni(
        Directory('${root.path}/copy$name'),
        source: server.url,
      ).renameSync('${packs.path}/$name');
      editPack(copy, (json) => json['version'] = version);
      return copy;
    }

    setUp(() => packs.createSync(recursive: true));

    test('swaps a downloaded update into place', () async {
      karenniAs('karenni', 'v1');
      karenniAs('.next-karenni', 'v2');

      expect(await applyPackUpdates(packs, library: library), [(name: 'Karenni', version: 'v2')]);
      expect(held(), ['karenni']);
      expect(await loadedVersion(), 'v2');
    });

    test('finishes a swap stopped after the pack in use was moved aside', () async {
      karenniAs('.old-karenni', 'v1');
      karenniAs('.next-karenni', 'v2');

      await applyPackUpdates(packs, library: library);
      expect(held(), ['karenni']);
      expect(await loadedVersion(), 'v2');
    });

    test('finishes a swap stopped before the old version was deleted', () async {
      karenniAs('.old-karenni', 'v1');
      karenniAs('karenni', 'v2');

      await applyPackUpdates(packs, library: library);
      expect(held(), ['karenni']);
      expect(await loadedVersion(), 'v2');
    });

    test('puts back a pack moved aside with no update to take its place', () async {
      karenniAs('.old-karenni', 'v1');

      await applyPackUpdates(packs, library: library);
      expect(held(), ['karenni']);
      expect(await loadedVersion(), 'v1');
    });

    test('keeps the version in use when the update no longer matches its files', () async {
      karenniAs('karenni', 'v1');
      final next = karenniAs('.next-karenni', 'v2');
      File('${next.path}/fonts/noto-sans-kayah-li-ofl.txt').writeAsStringSync('changed');

      expect(await applyPackUpdates(packs, library: library), isEmpty);
      expect(held(), ['karenni']);
      expect(await loadedVersion(), 'v1');
    });

    test('puts back a pack moved aside when its update no longer matches its files', () async {
      karenniAs('.old-karenni', 'v1');
      final next = karenniAs('.next-karenni', 'v2');
      File('${next.path}/fonts/noto-sans-kayah-li-ofl.txt').writeAsStringSync('changed');

      expect(await applyPackUpdates(packs, library: library), isEmpty);
      expect(held(), ['karenni']);
      expect(await loadedVersion(), 'v1');
    });

    test('swaps in an update beside a pack in use and an old version left over', () async {
      karenniAs('.old-karenni', 'v0');
      karenniAs('karenni', 'v1');
      karenniAs('.next-karenni', 'v2');

      expect(await applyPackUpdates(packs, library: library), [(name: 'Karenni', version: 'v2')]);
      expect(held(), ['karenni']);
      expect(await loadedVersion(), 'v2');
    });

    test('deletes what an interrupted download left behind', () async {
      karenniAs('karenni', 'v1');
      File('${packs.path}/.staging-0a1b2c3d/pack.json').createSync(recursive: true);

      await applyPackUpdates(packs, library: library);
      expect(held(), ['karenni']);
    });

    test('keeps a pack in use whose update cannot be moved into place, and updates the others', () async {
      karenniAs('karenni', 'v1');
      karenniAs('.next-karenni', 'v2');
      final second = karenniAs('second', 'v1');
      editPack(second, (json) => json['id'] = 'second');
      editPack(karenniAs('.next-second', 'v2'), (json) => json['id'] = 'second');
      Future<Directory> failingRename(Directory directory, String path) async {
        if (directory.path.endsWith('.next-karenni')) throw const FileSystemException('Made-up fault');
        return directory.rename(path);
      }

      final updated = await applyPackUpdates(packs, library: library, rename: failingRename);

      expect(updated, [(name: 'Karenni', version: 'v2')]);
      expect(held(), ['.next-karenni', 'karenni', 'second']);
      expect(
        {for (final pack in await loadInstalledPacks(packs, library: library)) pack.pack.id: pack.pack.version},
        {'karenni': 'v1', 'second': 'v2'},
      );
    });

    test(
      'updates the other packs when a pack cannot be put back, leaving it to be put back at the next start',
      () async {
        karenniAs('karenni', 'v1');
        karenniAs('.next-karenni', 'v2');
        final second = karenniAs('second', 'v1');
        editPack(second, (json) => json['id'] = 'second');
        editPack(karenniAs('.next-second', 'v2'), (json) => json['id'] = 'second');
        Future<Directory> failingRename(Directory directory, String path) async {
          if (path.endsWith('/karenni')) throw const FileSystemException('Made-up fault');
          return directory.rename(path);
        }

        expect(await applyPackUpdates(packs, library: library, rename: failingRename), [
          (name: 'Karenni', version: 'v2'),
        ]);
        expect((await loadInstalledPacks(packs, library: library)).single.pack.id, 'second');

        await applyPackUpdates(packs, library: library);
        expect(
          {for (final pack in await loadInstalledPacks(packs, library: library)) pack.pack.id: pack.pack.version},
          {'karenni': 'v2', 'second': 'v2'},
        );
      },
    );

    test('does nothing when no packs directory exists yet', () async {
      expect(await applyPackUpdates(Directory('${root.path}/missing'), library: library), isEmpty);
    });
  });

  group('what an update changes', () {
    final today = CalendarDate(2026, 12, 17);
    late InstalledPack installed;
    late CollectionStore store;

    setUp(() async {
      installed = await installer().install(server.url);
      store = await CollectionStore.open(Directory('${root.path}/collection'));
    });

    Future<InstalledPack> updateAndRestart() async {
      await installer().update(installed);
      await applyPackUpdates(packs, library: library);
      return (await loadInstalledPacks(packs, library: library)).single;
    }

    Speaker speakerOf(String id, InstalledPack open) => Speaker(
      id: id,
      variety: 'eky',
      scopes: const {ConsentScope.training},
      hasConsentAudio: false,
      consentedOn: today,
      consentVersion: open.pack.consentExplanation.version,
    );

    Future<Map<String, dynamic>> exportedRow(String name, String key, String value) async {
      final zip = File('${root.path}/export.zip');
      await writeExport(store, zip, on: today);
      final content = utf8.decode(ZipDecoder().decodeBytes(zip.readAsBytesSync()).findFile(name)!.readBytes()!);
      return const LineSplitter()
          .convert(content)
          .map((line) => jsonDecode(line) as Map<String, dynamic>)
          .firstWhere((row) => row[key] == value);
    }

    test('keeps and exports the recordings of a prompt the update removes', () async {
      final removed = installed.pack.prompts.first;
      await store.registerSpeaker(speakerOf('spk-0a0b0c', installed));
      final audio = File('${root.path}/clip.wav')..writeAsBytesSync(silentWav());
      await store.addRecording(
        Recording(
          id: 'rec-1',
          language: 'eky',
          script: 'Kali',
          text: '',
          textStatus: TextStatus.none,
          english: removed.english,
          mode: RecordingMode.phrase,
          promptId: removed.id,
          speaker: 'spk-0a0b0c',
          durationSeconds: 1,
          recordedOn: today,
          appVersion: '1.0.0',
        ),
        audio,
      );
      editPack(
        served,
        (json) => json
          ..['version'] = '2026-12-20'
          ..['prompts'] = [
            for (final prompt in json['prompts'] as List)
              if (prompt['id'] != removed.id) prompt,
          ],
      );

      final updated = await updateAndRestart();
      store = await CollectionStore.open(store.root);

      expect(updated.pack.prompts.map((prompt) => prompt.id), isNot(contains(removed.id)));
      expect(store.recordings.single.promptId, removed.id);
      expect((await exportedRow('manifest.jsonl', 'id', 'rec-1'))['prompt_id'], removed.id);
    });

    test('a changed consent explanation applies to speakers registered after it, not before', () async {
      final before = installed.pack.consentExplanation.version;
      await store.registerSpeaker(speakerOf('spk-0a0b0c', installed));
      editPack(
        served,
        (json) => json
          ..['version'] = '2026-12-20'
          ..['consent_explanation']['version'] = 'made-up-2',
      );

      final updated = await updateAndRestart();
      store = await CollectionStore.open(store.root);
      await store.registerSpeaker(speakerOf('spk-0d0e0f', updated));

      expect(
        {for (final speaker in store.speakers) speaker.id: speaker.consentVersion},
        {'spk-0a0b0c': before, 'spk-0d0e0f': 'made-up-2'},
      );
      expect((await exportedRow('speakers.jsonl', 'speaker', 'spk-0a0b0c'))['consent_version'], before);
    });
  });
}
