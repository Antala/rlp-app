import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/services/scratch_space.dart';

void main() {
  late Directory temporary;

  setUp(() async => temporary = await Directory.systemTemp.createTemp('temporary'));

  tearDown(() => temporary.delete(recursive: true));

  File put(String path) => File('${temporary.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync('voice');

  List<String> filesLeft() => [
    for (final entry in temporary.listSync(recursive: true))
      if (entry is File) entry.path.substring(temporary.path.length + 1),
  ];

  test('opening deletes clips, exports and share sheet copies an earlier run left behind', () async {
    put('clips/unsaved.wav');
    put('exports/karenni-2026-12-01.zip');
    put('share_plus/karenni-2026-12-01.zip');
    put('unrelated.txt');

    final scratch = await ScratchSpace.open(temporary);

    expect(filesLeft(), ['unrelated.txt']);
    expect(scratch.clips.existsSync(), isTrue);
  });

  test('deleting exports removes every zip and share sheet copy but keeps clips', () async {
    final scratch = await ScratchSpace.open(temporary);
    scratch.exportFile('karenni', CalendarDate(2026, 12, 14)).writeAsStringSync('zip');
    put('share_plus/karenni-2026-12-14.zip');
    final clip = File(scratch.newClipPath())..writeAsStringSync('voice');

    await scratch.deleteExports();

    expect(filesLeft(), ['clips/${clip.uri.pathSegments.last}']);
  });
}
