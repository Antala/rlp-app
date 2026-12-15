// TODO(community): the community chooses the picture set, and the colours, from a sheet of candidates.

/// A picture a speaker finds their number by.
enum SpeakerPicture {
  bird,
  fish,
  tree,
  flower,
  moon,
  sun,
  star,
  leaf,
  butterfly,
  elephant,
  turtle,
  rabbit,
  cat,
  dog,
  horse,
  buffalo,
  rooster,
  frog,
  mountain,
  rainbow,
  rice,
  banana,
  mango,
  corn;

  String get asset => 'assets/pictures/speakers/$name.png';
}

/// The circle behind a speaker's picture. Each differs from every other in
/// lightness as well as hue, so colour blindness never hides the difference.
enum SpeakerColour {
  darkBlue(0xFF1A237E),
  purple(0xFF8E24AA),
  red(0xFFE53935),
  orange(0xFFFB8C00),
  lightGreen(0xFFAED581),
  paleYellow(0xFFFFF9C4);

  const SpeakerColour(this.argb);

  final int argb;
}

typedef PictureChoice = ({SpeakerPicture picture, SpeakerColour colour});

/// Every choice, ordered so that the next one changes the picture before the colour.
final List<PictureChoice> allChoices = [
  for (final colour in SpeakerColour.values)
    for (final picture in SpeakerPicture.values) (picture: picture, colour: colour),
];

/// The choice a speaker has until they make one, from their id alone.
PictureChoice derivedChoice(String speakerId) {
  // FNV-1a, as String.hashCode is not promised to stay the same between releases.
  var hash = 0x811c9dc5;
  for (final unit in speakerId.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xFFFFFFFF;
  }
  return allChoices[hash % allChoices.length];
}

/// Gives each of [speakerIds], in registration order, the choice in [chosen]
/// or else its derived one, moving on to the next free choice where an
/// earlier speaker or a chosen one already holds it.
Map<String, PictureChoice> assignChoices(List<String> speakerIds, Map<String, PictureChoice> chosen) {
  final assigned = {
    for (final id in speakerIds)
      if (chosen[id] case final choice?) id: choice,
  };
  final taken = assigned.values.toSet();
  for (final id in speakerIds) {
    if (assigned.containsKey(id)) continue;
    var index = allChoices.indexOf(derivedChoice(id));
    for (var step = 0; step < allChoices.length && taken.contains(allChoices[index]); step++) {
      index = (index + 1) % allChoices.length;
    }
    assigned[id] = allChoices[index];
    taken.add(allChoices[index]);
  }
  return assigned;
}

Map<String, String> choiceToJson(PictureChoice choice) => {
  'picture': choice.picture.name,
  'colour': choice.colour.name,
};

/// Null when the stored picture or colour is no longer offered.
PictureChoice? choiceFromJson(Map<String, dynamic> json) {
  final picture = SpeakerPicture.values.asNameMap()[json['picture']];
  final colour = SpeakerColour.values.asNameMap()[json['colour']];
  if (picture == null || colour == null) return null;
  return (picture: picture, colour: colour);
}
