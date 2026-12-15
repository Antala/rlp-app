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

  test('counts each change', () async {
    final pictures = await SpeakerPictureStore.open(file, speakers: {'spk-0a1b2c'});
    await pictures.choose('spk-0a1b2c', bird);
    await pictures.forget('spk-0a1b2c');
    expect(pictures.revision.value, 2);
  });
}
