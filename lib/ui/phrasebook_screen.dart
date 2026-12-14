import 'package:flutter/material.dart';

import '../domain/consent_policy.dart';
import '../domain/language_pack.dart';
import '../domain/phrase_text.dart';
import '../domain/recording.dart';
import 'common.dart';

/// Lets a volunteer find a phrase and play a community member saying it.
class PhrasebookScreen extends StatefulWidget {
  const PhrasebookScreen({super.key});

  @override
  State<PhrasebookScreen> createState() => _PhrasebookScreenState();
}

class _PhrasebookScreenState extends State<PhrasebookScreen> {
  PromptCategory? _category;
  var _query = '';

  bool _matches(Prompt prompt, String text) {
    if (_category != null && prompt.category != _category) return false;
    final query = _query.trim().toLowerCase();
    return query.isEmpty || prompt.english.toLowerCase().contains(query) || text.toLowerCase().contains(query);
  }

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final strings = context.strings;
    final script = services.script.value;
    final speakers = services.store.speakersById;
    final entries = [
      for (final prompt in services.pack.prompts)
        (
          prompt: prompt,
          recordings: phrasebookRecordings(
            promptId: prompt.id,
            recordings: services.store.recordings,
            speakers: speakers,
          ),
        ),
    ];
    final shown = [
      for (final entry in entries)
        if (_matches(entry.prompt, phraseText(entry.prompt, script, entry.recordings))) entry,
    ];

    return Scaffold(
      appBar: AppBar(title: Text(strings.homePhrasebook)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: SearchBar(
              leading: const Icon(Icons.search),
              hintText: strings.search,
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          _CategoryChips(selected: _category, onSelected: (category) => setState(() => _category = category)),
          Expanded(
            child: ListView.separated(
              itemCount: shown.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) =>
                  _PhraseTile(prompt: shown[index].prompt, recordings: shown[index].recordings, script: script),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryChips extends StatelessWidget {
  const _CategoryChips({required this.selected, required this.onSelected});

  final PromptCategory? selected;
  final ValueChanged<PromptCategory?> onSelected;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        spacing: 8,
        children: [
          ChoiceChip(label: Text(strings.categoryAll), selected: selected == null, onSelected: (_) => onSelected(null)),
          for (final category in PromptCategory.values)
            ChoiceChip(
              avatar: Icon(categoryIcon(category)),
              label: Text(categoryLabel(strings, category)),
              selected: selected == category,
              onSelected: (_) => onSelected(category),
            ),
        ],
      ),
    );
  }
}

class _PhraseTile extends StatelessWidget {
  const _PhraseTile({required this.prompt, required this.recordings, required this.script});

  final Prompt prompt;
  final List<Recording> recordings;
  final String script;

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final text = phraseText(prompt, script, recordings);
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: Icon(categoryIcon(prompt.category), size: 32),
      title: Text(prompt.english, style: theme.textTheme.titleMedium),
      subtitle: text.isEmpty
          ? Text(context.strings.noText, style: TextStyle(color: theme.disabledColor))
          : ScriptText(text, script: script, style: theme.textTheme.headlineSmall),
      trailing: recordings.isEmpty
          ? Icon(Icons.volume_off, color: theme.disabledColor, semanticLabel: context.strings.noRecordingYet)
          : Badge.count(
              count: recordings.length,
              isLabelVisible: recordings.length > 1,
              child: PlayButton(path: services.store.audioFile(recordings.first.id).path),
            ),
      onTap: recordings.length > 1
          ? () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _PhraseRecordingsScreen(prompt: prompt, recordings: recordings, script: script),
              ),
            )
          : null,
    );
  }
}

/// Every playable recording of one phrase, as speakers say it differently.
class _PhraseRecordingsScreen extends StatelessWidget {
  const _PhraseRecordingsScreen({required this.prompt, required this.recordings, required this.script});

  final Prompt prompt;
  final List<Recording> recordings;
  final String script;

  @override
  Widget build(BuildContext context) {
    final store = context.services.store;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(prompt.english)),
      body: ListView(
        children: [
          for (final recording in recordings)
            ListTile(
              leading: PlayButton(path: store.audioFile(recording.id).path),
              title: recording.text.isEmpty
                  ? Text(context.strings.noText, style: TextStyle(color: theme.disabledColor))
                  : ScriptText(recording.text, script: recording.script, style: theme.textTheme.headlineSmall),
            ),
        ],
      ),
    );
  }
}
