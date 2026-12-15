import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/speaker_picture.dart';

/// Two made-up ids that derive the same picture and colour.
(String, String) collidingIds() {
  final seen = <PictureChoice, String>{};
  for (var n = 0; ; n++) {
    final id = 'spk-${n.toRadixString(16).padLeft(6, '0')}';
    final earlier = seen[derivedChoice(id)];
    if (earlier != null) return (earlier, id);
    seen[derivedChoice(id)] = id;
  }
}

void main() {
  test('every picture is bundled', () {
    for (final picture in SpeakerPicture.values) {
      expect(File(picture.asset).existsSync(), isTrue, reason: picture.asset);
    }
  });

  test('every two colours differ in lightness, not only in hue', () {
    double luminance(SpeakerColour colour) => Color(colour.argb).computeLuminance();
    for (final a in SpeakerColour.values) {
      for (final b in SpeakerColour.values) {
        if (a.index >= b.index) continue;
        final (light, dark) = (max(luminance(a), luminance(b)), min(luminance(a), luminance(b)));
        expect((light + 0.05) / (dark + 0.05), greaterThanOrEqualTo(1.48), reason: '$a and $b');
      }
    }
  });

  test('offers every pairing of picture and colour once', () {
    expect(allChoices.toSet(), hasLength(SpeakerPicture.values.length * SpeakerColour.values.length));
  });

  test('derives the same choice from the same id', () {
    expect(derivedChoice('spk-0a1b2c'), derivedChoice('spk-0a1b2c'));
    final derived = {for (var n = 0; n < 200; n++) derivedChoice('spk-${n.toRadixString(16).padLeft(6, '0')}')};
    expect(derived.length, greaterThan(50), reason: 'ids spread across the choices');
  });

  test('derives the same choice from an id in every release, whatever the order of the enums', () {
    expect(derivedChoice('spk-0a1b2c'), (picture: SpeakerPicture.sun, colour: SpeakerColour.paleYellow));
    expect(derivedChoice('spk-6a7b8c'), (picture: SpeakerPicture.leaf, colour: SpeakerColour.red));
    expect(derivedChoice('spk-abcdef'), (picture: SpeakerPicture.fish, colour: SpeakerColour.turquoise));
  });

  test('a speaker without a choice gets the one derived from their id', () {
    expect(assignChoices(['spk-0a1b2c'], const {}), {'spk-0a1b2c': derivedChoice('spk-0a1b2c')});
  });

  test('a chosen picture and colour is kept', () {
    const choice = (picture: SpeakerPicture.fish, colour: SpeakerColour.orange);
    expect(assignChoices(['spk-0a1b2c'], {'spk-0a1b2c': choice}), {'spk-0a1b2c': choice});
  });

  test('of two speakers deriving the same choice, the later registered moves to the next free one', () {
    final (first, second) = collidingIds();
    final derived = derivedChoice(first);
    final next = allChoices[(allChoices.indexOf(derived) + 1) % allChoices.length];

    expect(assignChoices([first, second], const {}), {first: derived, second: next});
    expect(assignChoices([second, first], const {}), {second: derived, first: next});
  });

  test('a derived choice moves aside for one a speaker chose', () {
    final derived = derivedChoice('spk-0a1b2c');
    final next = allChoices[(allChoices.indexOf(derived) + 1) % allChoices.length];

    final assigned = assignChoices(['spk-0a1b2c', 'spk-3d4e5f'], {'spk-3d4e5f': derived});
    expect(assigned, {'spk-0a1b2c': next, 'spk-3d4e5f': derived});
  });

  test('no two speakers share a choice', () {
    final ids = [for (var n = 0; n < 144; n++) 'spk-${(n * 7919).toRadixString(16).padLeft(6, '0')}'];
    expect(assignChoices(ids, const {}).values.toSet(), hasLength(144));
  });

  test('reads back what it writes, and nothing for a picture or colour no longer offered', () {
    const choice = (picture: SpeakerPicture.rooster, colour: SpeakerColour.paleYellow);
    expect(choiceFromJson(choiceToJson(choice)), choice);
    expect(choiceFromJson({'picture': 'unicorn', 'colour': 'red'}), isNull);
    expect(choiceFromJson({'picture': 'bird', 'colour': 'silver'}), isNull);
  });
}
