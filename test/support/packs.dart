import 'dart:io';

import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/domain/picture_library.dart';

/// The Karenni pack's source directory, as `make pack` zips it.
final karenniDirectory = Directory('packs/karenni');

String karenniJson() => File('${karenniDirectory.path}/pack.json').readAsStringSync();

LanguagePack karenniPack() => LanguagePack.parse(karenniJson());

/// The photo library bundled with the app.
PictureLibrary pictureLibrary() => PictureLibrary.parse(File(PictureLibrary.creditsAsset).readAsStringSync());
