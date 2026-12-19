import 'dart:convert';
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

  test('reads back the checker remembered for each pack', () async {
    final file = File('${root.path}/settings.json');
    await const AppSettings(checkers: {'karenni': 'spk-6a7b8c', 'madeup': 'spk-3d4e5f'}).save(file);
    final settings = await AppSettings.load(file);
    expect(settings.checkers, {'karenni': 'spk-6a7b8c', 'madeup': 'spk-3d4e5f'});
  });

  test('keeps only the speaker number for each remembered checker', () async {
    final file = File('${root.path}/settings.json');
    await const AppSettings(packId: 'karenni', checkers: {'karenni': 'spk-0a1b2c'}).save(file);
    final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    expect(json['checkers'], {'karenni': 'spk-0a1b2c'});
  });

  test('holds no speaker chosen to record, and drops one a file names', () async {
    final file = File('${root.path}/settings.json')
      ..writeAsStringSync(
        jsonEncode({
          'pack': 'karenni',
          'recorders': {'karenni': 'spk-0a1b2c'},
        }),
      );
    await (await AppSettings.load(file)).save(file);
    final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    expect(json.keys, unorderedEquals(['pack', 'script', 'region', 'update_on_mobile_data', 'checkers']));
    expect(file.readAsStringSync(), isNot(contains('spk-0a1b2c')));
  });

  test('remembers no checker before one is chosen', () async {
    final settings = await AppSettings.load(File('${root.path}/settings.json'));
    expect(settings.checkers, isEmpty);
  });

  test('ignores a damaged file', () async {
    final file = File('${root.path}/settings.json')..writeAsStringSync('{oops');
    final settings = await AppSettings.load(file);
    expect(settings.packId, isNull);
  });
}
