import 'package:flutter/material.dart';

import '../domain/speaker_picture.dart';
import 'common.dart';

/// A speaker's picture on its coloured circle, read by a screen reader as
/// the picture and colour. Empty for a speaker who has withdrawn.
class SpeakerBadge extends StatelessWidget {
  const SpeakerBadge({super.key, required this.speakerId, this.radius = 20});

  final String speakerId;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    return ListenableBuilder(
      listenable: Listenable.merge([services.pictures.revision, services.store.revision]),
      builder: (context, _) {
        final choice = services.speakerPictures[speakerId];
        if (choice == null) return const SizedBox.shrink();
        return Semantics(
          container: true,
          image: true,
          label: context.strings.speakerPicture(
            pictureLabel(context, choice.picture),
            colourLabel(context, choice.colour),
          ),
          child: _PictureCircle(choice: choice, radius: radius),
        );
      },
    );
  }
}

class _PictureCircle extends StatelessWidget {
  const _PictureCircle({required this.choice, required this.radius});

  final PictureChoice choice;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: radius * 2,
      height: radius * 2,
      padding: EdgeInsets.all(radius * 0.3),
      decoration: BoxDecoration(
        color: Color(choice.colour.argb),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.black26),
      ),
      child: Image.asset(choice.picture.asset, excludeFromSemantics: true),
    );
  }
}

/// Offers [speakerId] every picture and colour no other speaker on this
/// phone holds, keeping each choice as it is tapped.
class SpeakerPictureChooser extends StatefulWidget {
  const SpeakerPictureChooser({super.key, required this.speakerId});

  final String speakerId;

  @override
  State<SpeakerPictureChooser> createState() => _SpeakerPictureChooserState();
}

class _SpeakerPictureChooserState extends State<SpeakerPictureChooser> {
  SpeakerColour? _colour;

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    return ListenableBuilder(
      listenable: services.pictures.revision,
      builder: (context, _) {
        final assigned = services.speakerPictures;
        final current = assigned[widget.speakerId];
        if (current == null) return const SizedBox.shrink();
        final taken = {
          for (final MapEntry(:key, :value) in assigned.entries)
            if (key != widget.speakerId) value,
        };
        bool free(SpeakerPicture picture, SpeakerColour colour) => !taken.contains((picture: picture, colour: colour));
        final colour = _colour ?? current.colour;

        void choose(PictureChoice choice) => services.pictures.choose(widget.speakerId, choice);

        void chooseColour(SpeakerColour colour) {
          setState(() => _colour = colour);
          final picture = free(current.picture, colour)
              ? current.picture
              : SpeakerPicture.values.firstWhere((picture) => free(picture, colour));
          choose((picture: picture, colour: colour));
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (final option in SpeakerColour.values)
                  if (SpeakerPicture.values.any((picture) => free(picture, option)))
                    IconButton(
                      tooltip: colourLabel(context, option),
                      isSelected: option == colour,
                      onPressed: () => chooseColour(option),
                      icon: _ColourSwatch(colour: option, selected: option == colour),
                    ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (final picture in SpeakerPicture.values)
                  if (free(picture, colour))
                    IconButton(
                      tooltip: pictureLabel(context, picture),
                      isSelected: current == (picture: picture, colour: colour),
                      onPressed: () => choose((picture: picture, colour: colour)),
                      icon: _Selectable(
                        selected: current == (picture: picture, colour: colour),
                        child: _PictureCircle(choice: (picture: picture, colour: colour), radius: 24),
                      ),
                    ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _ColourSwatch extends StatelessWidget {
  const _ColourSwatch({required this.colour, required this.selected});

  final SpeakerColour colour;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final fill = Color(colour.argb);
    return _Selectable(
      selected: selected,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: fill,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.black26),
        ),
        child: selected ? Icon(Icons.check, color: fill.computeLuminance() > 0.3 ? Colors.black : Colors.white) : null,
      ),
    );
  }
}

/// Rings the chosen option, so the choice shows without relying on colour.
class _Selectable extends StatelessWidget {
  const _Selectable({required this.selected, required this.child});

  final bool selected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(width: 3, color: selected ? Theme.of(context).colorScheme.onSurface : Colors.transparent),
      ),
      child: child,
    );
  }
}

/// Opens [SpeakerPictureChooser] for [speakerId] in a sheet, until Done.
Future<void> showSpeakerPictureSheet(BuildContext context, String speakerId) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 12,
            children: [
              SpeakerBadge(speakerId: speakerId, radius: 32),
              Text(speakerId, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontFamily: 'monospace')),
            ],
          ),
          SpeakerPictureChooser(speakerId: speakerId),
          FilledButton.icon(
            icon: const Icon(Icons.check),
            label: Text(context.strings.done),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    ),
  ),
);

String pictureLabel(BuildContext context, SpeakerPicture picture) {
  final strings = context.strings;
  return switch (picture) {
    SpeakerPicture.bird => strings.pictureBird,
    SpeakerPicture.fish => strings.pictureFish,
    SpeakerPicture.tree => strings.pictureTree,
    SpeakerPicture.flower => strings.pictureFlower,
    SpeakerPicture.moon => strings.pictureMoon,
    SpeakerPicture.sun => strings.pictureSun,
    SpeakerPicture.star => strings.pictureStar,
    SpeakerPicture.leaf => strings.pictureLeaf,
    SpeakerPicture.butterfly => strings.pictureButterfly,
    SpeakerPicture.elephant => strings.pictureElephant,
    SpeakerPicture.turtle => strings.pictureTurtle,
    SpeakerPicture.rabbit => strings.pictureRabbit,
    SpeakerPicture.cat => strings.pictureCat,
    SpeakerPicture.dog => strings.pictureDog,
    SpeakerPicture.horse => strings.pictureHorse,
    SpeakerPicture.buffalo => strings.pictureBuffalo,
    SpeakerPicture.rooster => strings.pictureRooster,
    SpeakerPicture.frog => strings.pictureFrog,
    SpeakerPicture.mountain => strings.pictureMountain,
    SpeakerPicture.rainbow => strings.pictureRainbow,
    SpeakerPicture.rice => strings.pictureRice,
    SpeakerPicture.banana => strings.pictureBanana,
    SpeakerPicture.mango => strings.pictureMango,
    SpeakerPicture.corn => strings.pictureCorn,
  };
}

String colourLabel(BuildContext context, SpeakerColour colour) {
  final strings = context.strings;
  return switch (colour) {
    SpeakerColour.darkBlue => strings.colourDarkBlue,
    SpeakerColour.purple => strings.colourPurple,
    SpeakerColour.red => strings.colourRed,
    SpeakerColour.orange => strings.colourOrange,
    SpeakerColour.lightGreen => strings.colourLightGreen,
    SpeakerColour.paleYellow => strings.colourPaleYellow,
  };
}
