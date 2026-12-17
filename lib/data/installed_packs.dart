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
