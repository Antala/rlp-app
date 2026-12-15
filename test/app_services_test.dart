import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/app_services.dart';
import 'package:rlp_app/data/app_settings.dart';
import 'package:rlp_app/data/collection_store.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/services/model_store.dart';
import 'package:rlp_app/services/scratch_space.dart';

import 'support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUp(() async => root = await Directory.systemTemp.createTemp('services'));

  tearDown(() => root.delete(recursive: true));

  test('disposing creates no recorder or player that was never used', () async {
    final pack = LanguagePack.parse(File('assets/languages/karenni.json').readAsStringSync());
    final services = AppServices(
      packs: [pack],
      pack: pack,
      store: await CollectionStore.open(Directory('${root.path}/collection')),
      models: ModelStore(Directory('${root.path}/models')),
      scratch: await ScratchSpace.open(Directory('${root.path}/temporary')),
      settingsFile: File('${root.path}/settings.json'),
      settings: const AppSettings(),
      link: FakeBackendLink(),
    );

    await services.dispose();
  });
}
