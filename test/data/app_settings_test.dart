import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/app_settings.dart';

void main() {
  late Directory root;

  setUp(() async => root = await Directory.systemTemp.createTemp('settings'));
  tearDown(() => root.delete(recursive: true));

  test('is empty before anything is saved', () async {
    final settings = await AppSettings.load(File('${root.path}/settings.json'));
    expect(settings.packId, isNull);
    expect(settings.script, isNull);
    expect(settings.updateOnMobileData, isFalse);
  });

  test('reads back what was saved', () async {
    final file = File('${root.path}/settings.json');
    await const AppSettings(packId: 'karenni', script: 'Latn', region: 'AU', updateOnMobileData: true).save(file);
    final settings = await AppSettings.load(file);
    expect(settings.packId, 'karenni');
    expect(settings.updateOnMobileData, isTrue);
    expect(settings.script, 'Latn');
    expect(settings.region, 'AU');
  });

  test('ignores a damaged file', () async {
    final file = File('${root.path}/settings.json')..writeAsStringSync('{oops');
    final settings = await AppSettings.load(file);
    expect(settings.packId, isNull);
  });
}
