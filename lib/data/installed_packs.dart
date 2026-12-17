import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../domain/language_pack.dart';

/// A language pack installed on this phone, with the address it came from.
class InstalledPack {
  const InstalledPack({required this.pack, required this.source, required this.directory});

  final LanguagePack pack;

  /// The address of the `pack.json` it was installed from.
  final Uri source;
  final Directory directory;

  /// One of the files [pack] lists.
  File fileOf(String path) => File('${directory.path}/$path');
}

/// The name of the file beside `pack.json` that keeps the address a pack came from. No path a pack lists may
/// start with a dot, so none can take its place.
const sourceFileName = '.source.json';

/// Every pack installed under [packs] that opens, in id order. One that does not is left out, with its files kept.
Future<List<InstalledPack>> loadInstalledPacks(Directory packs, {required Set<String> library}) async {
  if (!await packs.exists()) return const [];
  final directories = [
    for (final entry in await packs.list().toList())
      if (entry is Directory && !_nameOf(entry).startsWith('.')) entry,
  ]..sort((a, b) => a.path.compareTo(b.path));
  final installed = <InstalledPack>[];
  for (final directory in directories) {
    try {
      installed.add(await openInstalledPack(directory, library: library));
    } on LanguagePackException {
      continue;
    } on IOException {
      continue;
    }
  }
  return installed;
}

/// The name and version a pack was updated to.
typedef PackUpdate = ({String name, String version});

/// Puts each update downloaded into `.next-<id>` in place of pack `<id>`, finishes or undoes a swap that stopped
/// part-way, and deletes what an interrupted download left. Returns the packs updated.
///
/// Must run before any pack is opened. An update that no longer matches its files is deleted, keeping the pack in use.
Future<List<PackUpdate>> applyPackUpdates(
  Directory packs, {
  required Set<String> library,
  DirectoryRename rename = _rename,
}) async {
  if (!await packs.exists()) return const [];
  final names = [
    for (final entry in await packs.list().toList())
      if (entry is Directory) _nameOf(entry),
  ];
  for (final name in names.where((name) => name.startsWith('.staging-'))) {
    await Directory('${packs.path}/$name').delete(recursive: true);
  }
  final updated = <PackUpdate>[];
  for (final name in names.where((name) => name.startsWith(_nextPrefix))) {
    try {
      final update = await _swap(packs, name.substring(_nextPrefix.length), library: library, rename: rename);
      if (update != null) updated.add(update);
    } on IOException {
      // The next start finishes or undoes this swap.
      continue;
    }
  }
  for (final name in names.where((name) => name.startsWith(_oldPrefix))) {
    try {
      await _restore(packs, name.substring(_oldPrefix.length), rename: rename);
    } on IOException {
      continue;
    }
  }
  return updated;
}

/// Renames [directory] to [path].
typedef DirectoryRename = Future<Directory> Function(Directory directory, String path);

Future<Directory> _rename(Directory directory, String path) => directory.rename(path);

const _nextPrefix = '.next-';
const _oldPrefix = '.old-';

/// Moves pack [id] aside to `.old-<id>`, renames `.next-<id>` to `<id>`, then deletes `.old-<id>`,
/// so that a stop between any two steps leaves [_restore] or the next start a complete pack.
Future<PackUpdate?> _swap(
  Directory packs,
  String id, {
  required Set<String> library,
  required DirectoryRename rename,
}) async {
  final live = Directory('${packs.path}/$id');
  final next = Directory('${packs.path}/$_nextPrefix$id');
  final old = Directory('${packs.path}/$_oldPrefix$id');
  final LanguagePack pack;
  try {
    pack = await _openUpdate(next, id, library: library);
  } on LanguagePackException {
    await next.delete(recursive: true);
    return null;
  } on IOException {
    await next.delete(recursive: true);
    return null;
  }
  try {
    if (await live.exists()) {
      if (await old.exists()) await old.delete(recursive: true);
      await rename(live, old.path);
    }
    await rename(next, live.path);
  } on IOException {
    if (await old.exists() && !await live.exists()) await rename(old, live.path);
    return null;
  }
  if (await old.exists()) await old.delete(recursive: true);
  return (name: pack.name, version: pack.version);
}

/// Checks the update to pack [id] in [directory] as [openInstalledPack] checks an installed pack.
Future<LanguagePack> _openUpdate(Directory directory, String id, {required Set<String> library}) async {
  final pack = LanguagePack.parse(await File('${directory.path}/pack.json').readAsString());
  if (pack.id != id) throw LanguagePackException('Pack ${pack.id} is an update to $id');
  pack.requireLibrary(library);
  await requireFilesMatch(directory, pack);
  await readPackSource(directory);
  return pack;
}

/// Deletes `.old-<id>` once pack [id] is in place, or else puts it back.
Future<void> _restore(Directory packs, String id, {required DirectoryRename rename}) async {
  final old = Directory('${packs.path}/$_oldPrefix$id');
  if (!await old.exists()) return;
  final live = Directory('${packs.path}/$id');
  if (await live.exists()) {
    await old.delete(recursive: true);
    return;
  }
  await rename(old, live.path);
}

/// Opens the pack in [directory], checking each file it lists and each library picture it names.
///
/// Fails with [LanguagePackException], naming the fault, when the pack cannot be used.
Future<InstalledPack> openInstalledPack(Directory directory, {required Set<String> library}) async {
  final pack = LanguagePack.parse(await File('${directory.path}/pack.json').readAsString());
  final name = _nameOf(directory);
  if (pack.id != name) throw LanguagePackException('Pack ${pack.id} is installed as $name');
  pack.requireLibrary(library);
  await requireFilesMatch(directory, pack);
  return InstalledPack(pack: pack, source: await readPackSource(directory), directory: directory);
}

/// Throws [LanguagePackException] unless every file [pack] lists is in [directory] with its size and checksum.
Future<void> requireFilesMatch(Directory directory, LanguagePack pack) async {
  for (final file in pack.files) {
    final candidate = File('${directory.path}/${file.path}');
    if (!await candidate.exists() || await candidate.length() != file.bytes) {
      throw LanguagePackException('File ${file.path} is missing or not ${file.bytes} bytes');
    }
    if ((await sha256.bind(candidate.openRead()).first).toString() != file.sha256) {
      throw LanguagePackException('File ${file.path} does not match its checksum');
    }
  }
}

String _nameOf(Directory directory) => directory.uri.pathSegments.lastWhere((part) => part.isNotEmpty);

/// The address the pack in [directory] was installed from, failing with [LanguagePackException] when it cannot be read.
Future<Uri> readPackSource(Directory directory) async {
  final file = File('${directory.path}/$sourceFileName');
  try {
    final json = jsonDecode(await file.readAsString());
    if (json case {'url': final String url}) return Uri.parse(url);
  } on FormatException {
    // Reported below with the missing case.
  } on IOException {
    // Reported below with the missing case.
  }
  throw LanguagePackException('The address the pack came from cannot be read');
}

/// Registers a font family made of [files].
typedef FontRegistrar = Future<void> Function(String family, List<Uint8List> files);

/// Loads each pack's script fonts under the pack's own family names, once for the life of the process,
/// as a loaded family cannot be unloaded.
class PackFonts {
  PackFonts({this.register = _loadWithFontLoader});

  /// The fonts loaded into this app.
  static final app = PackFonts();

  final FontRegistrar register;
  final _loaded = <String>{};

  Future<void> load(InstalledPack installed) async {
    final pack = installed.pack;
    for (final script in pack.scripts) {
      final font = script.font;
      final family = pack.fontFamily(script.code);
      if (font == null || family == null || !_loaded.add(family)) continue;
      try {
        await register(family, [for (final path in font.files) await installed.fileOf(path).readAsBytes()]);
      } catch (_) {
        _loaded.remove(family);
        rethrow;
      }
    }
  }
}

Future<void> _loadWithFontLoader(String family, List<Uint8List> files) {
  final loader = FontLoader(family);
  for (final file in files) {
    loader.addFont(Future.value(ByteData.sublistView(file)));
  }
  return loader.load();
}
