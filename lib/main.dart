import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'app_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final licence = await rootBundle.loadString('assets/fonts/NotoSansKayahLi-OFL.txt');
    yield LicenseEntryWithLineBreaks(['Noto Sans Kayah Li'], licence);
  });
  runApp(RlpApp(services: await AppServices.load()));
}
