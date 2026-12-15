import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'app_services.dart';
import 'ui/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final licence = await rootBundle.loadString('assets/fonts/NotoSansKayahLi-OFL.txt');
    yield LicenseEntryWithLineBreaks(['Noto Sans Kayah Li'], licence);
  });
  LicenseRegistry.addLicense(() async* {
    final licence = await rootBundle.loadString('assets/pictures/speakers/NotoEmoji-Apache-2.0.txt');
    yield LicenseEntryWithLineBreaks([
      'Noto Emoji',
    ], 'Speaker pictures from Noto Emoji, https://github.com/googlefonts/noto-emoji, by Google Inc.\n\n$licence');
  });
  final services = await AppServices.load();
  LicenseRegistry.addLicense(() => Stream.fromIterable(pictureLicences(services.packs)));
  runApp(RlpApp(services: services));
}
