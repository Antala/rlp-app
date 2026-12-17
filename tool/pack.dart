import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:rlp_app/domain/language_pack.dart';

/// Writes `build/packs/<pack>.zip` from `packs/<pack>/`, for upload on a server's dashboard.
Future<void> main(List<String> arguments) async {
  if (arguments.length != 1) {
    stderr.writeln('usage: dart run tool/pack.dart <pack>');
    exit(2);
  }
  final name = arguments.single;
  final zip = File('build/packs/$name.zip');
  try {
    await writePackZip(Directory('packs/$name'), zip);
  } on LanguagePackException catch (error) {
    stderr.writeln(error.message);
    exit(1);
  }
  stdout.writeln(zip.path);
}

/// Zips `pack.json` from [source] and every file it lists, with `pack.json` at the root, into [zip].
///
/// Fails with [LanguagePackException], writing nothing, unless each listed file matches its size and checksum.
/// A file the pack does not list stays out, as a server refuses a zip holding one.
Future<void> writePackZip(Directory source, File zip) async {
  final manifest = await File('${source.path}/pack.json').readAsBytes();
  final pack = LanguagePack.parse(utf8.decode(manifest));
  final archive = Archive()..addFile(ArchiveFile.bytes('pack.json', manifest));
  for (final file in pack.files) {
    final candidate = File('${source.path}/${file.path}');
    final bytes = await candidate.exists() ? await candidate.readAsBytes() : null;
    if (bytes == null || bytes.length != file.bytes || sha256.convert(bytes).toString() != file.sha256) {
      throw LanguagePackException('File ${file.path} is missing or does not match its size and checksum');
    }
    archive.addFile(ArchiveFile.bytes(file.path, bytes));
  }
  await zip.parent.create(recursive: true);
  await zip.writeAsBytes(ZipEncoder().encodeBytes(archive));
}
