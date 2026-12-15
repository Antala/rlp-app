import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_services.dart';
import '../domain/language_pack.dart';
import '../l10n/app_localizations.dart';
import '../services/clip_player.dart';

extension LocalizationsOf on BuildContext {
  AppLocalizations get strings => AppLocalizations.of(this);

  AppServices get services => ServicesScope.of(this);

  void showMessage(String message) => ScaffoldMessenger.of(this).showSnackBar(SnackBar(content: Text(message)));
}

/// A licence entry for each source the packs' pictures come from, crediting it as its licence asks.
Iterable<LicenseEntry> pictureLicences(List<LanguagePack> packs) sync* {
  final seen = <String>{};
  for (final pack in packs) {
    for (final source in pack.pictureSources) {
      if (!seen.add(source.id)) continue;
      final credits = [
        for (final prompt in pack.prompts)
          if (prompt.picture?.source == source.id && prompt.picture?.credit != null)
            '${prompt.english}: ${prompt.picture!.credit}',
        for (final (index, badge) in pack.badges.indexed)
          if (badge.source == source.id && badge.credit != null) 'Badge ${index + 1}: ${badge.credit}',
        if (pack.completionBadge case final completion?
            when completion.source == source.id && completion.credit != null)
          'Completion badge: ${completion.credit}',
      ];
      yield LicenseEntryWithLineBreaks([
        source.name,
      ], [?source.attribution, 'Licence: ${source.licence}', ?source.url, ...credits].join('\n\n'));
    }
  }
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

/// Text in a pack script, drawn with that script's bundled font.
class ScriptText extends StatelessWidget {
  const ScriptText(this.text, {super.key, required this.script, this.style});

  final String text;
  final String script;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final font = context.services.pack.script(script).font;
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
  PlayButton({super.key, required String path, this.size = 48}) : _play = ((player) => player.play(path));

  PlayButton.asset({super.key, required String asset, this.size = 48}) : _play = ((player) => player.playAsset(asset));

  final Future<void> Function(ClipPlayer player) _play;
  final double size;

  @override
  State<PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<PlayButton> {
  var _playing = false;

  Future<void> _toggle() async {
    final player = context.services.player;
    if (_playing) {
      await player.stop();
      return;
    }
    setState(() => _playing = true);
    try {
      await widget._play(player);
    } finally {
      if (mounted) {
        setState(() => _playing = false);
      }
    }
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
      child: Image.asset(symbol.file, width: radius * 2, height: radius * 2, fit: BoxFit.cover),
    );
  }
}
