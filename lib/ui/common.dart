import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_services.dart';
import '../data/installed_packs.dart';
import '../domain/language_pack.dart';
import '../domain/picture_library.dart';
import '../l10n/app_localizations.dart';
import '../services/clip_player.dart';

extension LocalizationsOf on BuildContext {
  AppLocalizations get strings => AppLocalizations.of(this);

  AppServices get services => ServicesScope.of(this);

  void showMessage(String message) => ScaffoldMessenger.of(this).showSnackBar(SnackBar(content: Text(message)));
}

/// A licence entry for the photo library, then for each source [packs]' own pictures come from,
/// crediting each picture as its licence asks.
Iterable<LicenseEntry> pictureLicences(PictureLibrary library, List<LanguagePack> packs) sync* {
  final photos = library.source;
  yield LicenseEntryWithLineBreaks(
    [photos.name],
    [
      ?photos.attribution,
      'Licence: ${photos.licence}',
      ?photos.url,
      for (final MapEntry(key: name, value: credit) in library.credits.entries) '$name: $credit',
    ].join('\n\n'),
  );
  for (final pack in packs) {
    for (final source in pack.pictureSources) {
      bool fromSource(PackPicture? picture) => picture is FilePicture && picture.source == source.id;
      final credits = [
        for (final prompt in pack.prompts)
          if (prompt.picture case final FilePicture picture when fromSource(picture))
            '${prompt.english}: ${picture.credit}',
        for (final (index, badge) in pack.badges.indexed)
          if (badge case final FilePicture picture when fromSource(picture)) 'Badge ${index + 1}: ${picture.credit}',
        if (pack.completionBadge case final FilePicture completion when fromSource(completion))
          'Completion badge: ${completion.credit}',
      ];
      yield LicenseEntryWithLineBreaks([
        source.name,
      ], [?source.attribution, 'Licence: ${source.licence}', ?source.url, ...credits].join('\n\n'));
    }
  }
}

/// A licence entry for each font [installed] packs carry, with the licence text the pack gives it.
Stream<LicenseEntry> fontLicences(List<InstalledPack> installed) async* {
  final seen = <String>{};
  for (final each in installed) {
    for (final script in each.pack.scripts) {
      final font = script.font;
      if (font == null || !seen.add(font.name)) continue;
      yield LicenseEntryWithLineBreaks([font.name], await each.fileOf(font.licence).readAsString());
    }
  }
}

/// Every licence entry of the photo library and of the packs [installed] gives at the time of asking.
Stream<LicenseEntry> appLicences({
  required Future<PictureLibrary> Function() library,
  required Future<List<InstalledPack>> Function() installed,
}) async* {
  final packs = await installed();
  yield* Stream.fromIterable(pictureLicences(await library(), [for (final each in packs) each.pack]));
  yield* fontLicences(packs);
}

/// The icon a topic names, or a speech bubble for a name the app does not know.
IconData topicIcon(PromptTopic topic) => _topicIcons[topic.icon] ?? Icons.chat_bubble;

const _topicIcons = {
  'greetings': Icons.waving_hand,
  'numbers-time': Icons.schedule,
  'emergency': Icons.emergency,
  'health': Icons.local_hospital,
  'pharmacy': Icons.medication,
  'body': Icons.accessibility_new,
  'hospital': Icons.local_hotel,
  'police': Icons.local_police,
  'government': Icons.account_balance,
  'housing': Icons.home,
  'shopping': Icons.shopping_cart,
  'food': Icons.restaurant,
  'money': Icons.payments,
  'work': Icons.work,
  'school': Icons.school,
  'early-childhood': Icons.child_care,
  'transport': Icons.directions_bus,
  'driving': Icons.directions_car,
  'phone': Icons.smartphone,
  'post': Icons.local_post_office,
  'directions': Icons.signpost,
  'family': Icons.family_restroom,
  'weather-clothing': Icons.checkroom,
  'community': Icons.groups,
  'interpreter': Icons.translate,
  'everyday': Icons.chat_bubble,
};

/// Names a speaker's variety: a pack language, or other or unknown.
String varietyLabel(BuildContext context, String variety) => switch (variety) {
  'other' => context.strings.varietyOther,
  'unknown' => context.strings.varietyUnknown,
  _ => context.services.pack.languageName(variety),
};

/// Text in a pack script, drawn with the font the pack gives that script.
class ScriptText extends StatelessWidget {
  const ScriptText(this.text, {super.key, required this.script, this.style});

  final String text;
  final String script;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final font = context.services.pack.fontFamily(script);
    return Text(text, style: (style ?? const TextStyle()).copyWith(fontFamily: font));
  }
}

/// A large icon-led button for the home grid and mode choices.
class BigTile extends StatelessWidget {
  const BigTile({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    return Card.filled(
      color: colours.surfaceContainerHigh,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 56, color: colours.primary),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(color: colours.onSurface),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Plays one file through the shared player, showing stop while it plays.
class PlayButton extends StatefulWidget {
  PlayButton({super.key, required String path, this.size = 48, this.playOnShow = false})
    : _play = ((player) => player.play(path));

  final Future<void> Function(ClipPlayer player) _play;
  final double size;

  /// Whether the clip plays as soon as the button is first shown, without a tap.
  final bool playOnShow;

  @override
  State<PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<PlayButton> {
  /// The player this button's clip is playing on; null when it is not playing.
  ClipPlayer? _playingOn;

  bool get _playing => _playingOn != null;

  ModalRoute<Object?>? _route;

  @override
  void initState() {
    super.initState();
    if (!widget.playOnShow) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_toggle());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  Future<void> _toggle() async {
    final player = context.services.player;
    if (_playing) {
      await player.stop();
      return;
    }
    setState(() => _playingOn = player);
    try {
      await widget._play(player);
    } finally {
      if (mounted) {
        setState(() => _playingOn = null);
      }
    }
  }

  @override
  void dispose() {
    // Stop the clip once its screen has closed, but not when the button only scrolls out of view.
    if (_route?.isActive != true) unawaited(_playingOn?.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton.filledTonal(
      iconSize: widget.size,
      tooltip: _playing ? context.strings.stop : context.strings.play,
      icon: Icon(_playing ? Icons.stop : Icons.play_arrow),
      onPressed: _toggle,
    );
  }
}

/// A search box over prompts, and a chip per topic to narrow them to one.
class PromptFilterBar extends StatelessWidget {
  const PromptFilterBar({
    super.key,
    required this.topics,
    required this.selectedTopic,
    required this.onSearch,
    required this.onTopic,
  });

  final List<PromptTopic> topics;

  /// The chosen topic's id; null for all topics.
  final String? selectedTopic;
  final ValueChanged<String> onSearch;
  final ValueChanged<String?> onTopic;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: SearchBar(leading: const Icon(Icons.search), hintText: context.strings.search, onChanged: onSearch),
        ),
        _TopicChips(
          topics: topics,
          script: context.services.script.value,
          selected: selectedTopic,
          onSelected: onTopic,
        ),
      ],
    );
  }
}

class _TopicChips extends StatelessWidget {
  const _TopicChips({required this.topics, required this.script, required this.selected, required this.onSelected});

  final List<PromptTopic> topics;
  final String script;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        spacing: 8,
        children: [
          ChoiceChip(label: Text(strings.topicAll), selected: selected == null, onSelected: (_) => onSelected(null)),
          for (final topic in topics)
            ChoiceChip(
              avatar: Icon(topicIcon(topic)),
              label: topic.textIn(script).trim().isEmpty
                  ? Text(topic.english)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(topic.english),
                        ScriptText(topic.textIn(script), script: script),
                      ],
                    ),
              selected: selected == topic.id,
              onSelected: (_) => onSelected(topic.id),
            ),
        ],
      ),
    );
  }
}

/// An earned badge: the pack's [symbol] for it, or a star when the pack has none.
class EarnedBadge extends StatelessWidget {
  const EarnedBadge({super.key, required this.symbol, required this.radius});

  final PackPicture? symbol;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final symbol = this.symbol;
    if (symbol == null) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: Colors.amber,
        child: Icon(Icons.star, size: radius * 1.2, color: Colors.black87),
      );
    }
    return ClipOval(
      child: PackPictureImage(symbol, width: radius * 2, height: radius * 2, fit: BoxFit.cover),
    );
  }
}

/// A pack's picture: a photo from the app's library, or a file of the open pack.
class PackPictureImage extends StatelessWidget {
  const PackPictureImage(this.picture, {super.key, this.fit, this.width, this.height, this.semanticLabel});

  final PackPicture picture;
  final BoxFit? fit;
  final double? width;
  final double? height;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => switch (picture) {
    LibraryPicture(:final name) => Image.asset(
      PictureLibrary.assetOf(name),
      fit: fit,
      width: width,
      height: height,
      semanticLabel: semanticLabel,
    ),
    FilePicture(:final path) => Image.file(
      context.services.fileOf(path),
      fit: fit,
      width: width,
      height: height,
      semanticLabel: semanticLabel,
    ),
  };
}
