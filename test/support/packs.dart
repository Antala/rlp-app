import 'dart:convert';
import 'dart:io';

import 'package:rlp_app/data/installed_packs.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/domain/picture_library.dart';

/// The Karenni pack's source directory, as `make pack` zips it.
final karenniDirectory = Directory('packs/karenni');

String karenniJson() => File('${karenniDirectory.path}/pack.json').readAsStringSync();

LanguagePack karenniPack() => LanguagePack.parse(karenniJson());

/// The photo library bundled with the app.
PictureLibrary pictureLibrary() => PictureLibrary.parse(File(PictureLibrary.creditsAsset).readAsStringSync());

/// Where the Karenni pack is said to come from in tests.
final karenniSource = Uri.parse('https://packs.example/karenni/pack.json');

/// Installs a copy of the Karenni pack under [packs], as the installer leaves it, from [source].
Directory installKarenni(Directory packs, {Uri? source}) {
  final directory = Directory('${packs.path}/karenni');
  for (final file in karenniDirectory.listSync(recursive: true).whereType<File>()) {
    final relative = file.path.substring(karenniDirectory.path.length + 1);
    if (relative == 'README.md') continue;
    File('${directory.path}/$relative')
      ..createSync(recursive: true)
      ..writeAsBytesSync(file.readAsBytesSync());
  }
  File('${directory.path}/$sourceFileName').writeAsStringSync(jsonEncode({'url': '${source ?? karenniSource}'}));
  return directory;
}

/// The installed Karenni pack, read from its source directory.
InstalledPack karenniInstalled() =>
    InstalledPack(pack: karenniPack(), source: karenniSource, directory: karenniDirectory);
