import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/speaker_picture_store.dart';
import 'package:rlp_app/domain/speaker_picture.dart';

const bird = (picture: SpeakerPicture.bird, colour: SpeakerColour.darkBlue);
const fish = (picture: SpeakerPicture.fish, colour: SpeakerColour.orange);

void main() {
  late Directory root;
  late File file;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('pictures');
    file = File('${root.path}/pictures.json');
  });

  tearDown(() => root.delete(recursive: true));

  test('holds nothing before any choice', () async {
    final pictures = await SpeakerPictureStore.open(file, speakers: {'spk-0a1b2c'});
    expect(pictures.chosen, isEmpty);
  });

  test('keeps a choice, and a change to it, across reopening', () async {
    final pictures = await SpeakerPictureStore.open(file, speakers: {'spk-0a1b2c'});
    await pictures.choose('spk-0a1b2c', bird);
    await pictures.choose('spk-0a1b2c', fish);

    final reopened = await SpeakerPictureStore.open(file, speakers: {'spk-0a1b2c'});
    expect(reopened.chosen, {'spk-0a1b2c': fish});
  });

  test('forgetting a speaker deletes their entry from the file', () async {
    final pictures = await SpeakerPictureStore.open(file, speakers: {'spk-0a1b2c', 'spk-3d4e5f'});
    await pictures.choose('spk-0a1b2c', bird);
    await pictures.choose('spk-3d4e5f', fish);
    await pictures.forget('spk-0a1b2c');

    expect(pictures.chosen, {'spk-3d4e5f': fish});
    expect(file.readAsStringSync(), isNot(contains('spk-0a1b2c')));
  });

  test('opening deletes the entries of speakers no longer current', () async {
    final pictures = await SpeakerPictureStore.open(file, speakers: {'spk-0a1b2c', 'spk-3d4e5f'});
    await pictures.choose('spk-0a1b2c', bird);
    await pictures.choose('spk-3d4e5f', fish);

    final reopened = await SpeakerPictureStore.open(file, speakers: {'spk-3d4e5f'});
    expect(reopened.chosen, {'spk-3d4e5f': fish});
    expect(file.readAsStringSync(), isNot(contains('spk-0a1b2c')));
  });

  test('opening drops an entry whose picture is no longer offered', () async {
    file.writeAsStringSync(
      jsonEncode({
        'spk-0a1b2c': {'picture': 'unicorn', 'colour': 'red'},
        'spk-3d4e5f': choiceToJson(fish),
      }),
    );
    final pictures = await SpeakerPictureStore.open(file, speakers: {'spk-0a1b2c', 'spk-3d4e5f'});
    expect(pictures.chosen, {'spk-3d4e5f': fish});
  });

  test('opening a file that is not JSON, or not an object, holds nothing and rewrites it', () async {
    for (final unreadable in ['{"spk-0a1b2c": ', '[1, 2]', '"bird"', 'null']) {
      file.writeAsStringSync(unreadable);
      final pictures = await SpeakerPictureStore.open(file, speakers: {'spk-0a1b2c'});
      expect(pictures.chosen, isEmpty, reason: unreadable);
      expect(jsonDecode(file.readAsStringSync()), <String, dynamic>{}, reason: unreadable);
    }
  });

  test('opening a file with bytes that are not UTF-8 holds nothing and rewrites it', () async {
    file.writeAsBytesSync([0xFF, 0xFE, 0x7B]);
    final pictures = await SpeakerPictureStore.open(file, speakers: {'spk-0a1b2c'});
    expect(pictures.chosen, isEmpty);
    expect(jsonDecode(file.readAsStringSync()), <String, dynamic>{});
  });

  test('opening a file that cannot be read holds nothing', () async {
    file.writeAsStringSync(jsonEncode({'spk-0a1b2c': choiceToJson(fish)}));
    Process.runSync('chmod', ['000', file.path]);
    addTearDown(() => Process.runSync('chmod', ['600', file.path]));

    final pictures = await SpeakerPictureStore.open(file, speakers: {'spk-0a1b2c'});
    expect(pictures.chosen, isEmpty);
  });

  test('opening an unreadable file it cannot rewrite holds nothing', () async {
    file.writeAsStringSync('{"spk-0a1b2c": ');
    Process.runSync('chmod', ['555', root.path]);
    addTearDown(() => Process.runSync('chmod', ['755', root.path]));

    final pictures = await SpeakerPictureStore.open(file, speakers: {'spk-0a1b2c'});
    expect(pictures.chosen, isEmpty);
  });

  test('opening skips malformed entries, keeps the good ones and rewrites the file', () async {
    file.writeAsStringSync(
      jsonEncode({
        'spk-000001': 'bird',
        'spk-000002': ['bird', 'darkBlue'],
        'spk-000003': {'picture': 7, 'colour': 'red'},
        'spk-000004': {'picture': 'bird'},
        'spk-3d4e5f': choiceToJson(fish),
      }),
    );
    final speakers = {'spk-000001', 'spk-000002', 'spk-000003', 'spk-000004', 'spk-3d4e5f'};
    final pictures = await SpeakerPictureStore.open(file, speakers: speakers);

    expect(pictures.chosen, {'spk-3d4e5f': fish});
    expect(jsonDecode(file.readAsStringSync()), {'spk-3d4e5f': choiceToJson(fish)});
  });

  test('a write that fails leaves no temporary file behind', () async {
    final pictures = await SpeakerPictureStore.open(file, speakers: {'spk-0a1b2c'});
    Directory(file.path).createSync();

    await expectLater(pictures.choose('spk-0a1b2c', bird), throwsA(isA<FileSystemException>()));

    expect(root.listSync().map((entry) => entry.path).where((path) => path.endsWith('.tmp')), isEmpty);
  });

  test('counts each change', () async {
    final pictures = await SpeakerPictureStore.open(file, speakers: {'spk-0a1b2c'});
    await pictures.choose('spk-0a1b2c', bird);
    await pictures.forget('spk-0a1b2c');
    expect(pictures.revision.value, 2);
  });
}
