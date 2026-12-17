import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'app_services.dart';
import 'data/installed_packs.dart';
import 'services/pack_installer.dart';
import 'ui/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final licence = await rootBundle.loadString('assets/pictures/speakers/NotoEmoji-Apache-2.0.txt');
    yield LicenseEntryWithLineBreaks([
      'Noto Emoji',
    ], 'Speaker pictures from Noto Emoji, https://github.com/googlefonts/noto-emoji, by Google Inc.\n\n$licence');
  });
  LicenseRegistry.addLicense(() => appLicences(library: loadPictureLibrary, installed: _installedPacks));
  final updated = await _applyPackUpdates();
  final AppServices services;
  try {
    services = await AppServices.load();
  } on NoPackInstalled {
    final library = await loadPictureLibrary();
    runApp(
      AddLanguageApp(
        installer: PackInstaller(await packsDirectory(), library: library.names, allowLocalServer: kDebugMode),
      ),
    );
    return;
  } on UnreadablePackException catch (unreadable) {
    runApp(UnreadablePackApp(unreadable: unreadable, open: _openInstead));
    return;
  }
  runApp(RlpApp(services: services, updated: updated));
}

Future<List<PackUpdate>> _applyPackUpdates() async {
  try {
    return await applyPackUpdates(await packsDirectory(), library: (await loadPictureLibrary()).names);
  } on IOException {
    // An update left part-way is finished or undone at the next start.
    return const [];
  }
}

Future<List<InstalledPack>> _installedPacks() async =>
    loadInstalledPacks(await packsDirectory(), library: (await loadPictureLibrary()).names);

Future<void> _openInstead(String packId) async => runApp(RlpApp(services: await AppServices.loadInstead(packId)));
