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
  String? _topic;
  var _query = '';

  bool _matches(Prompt prompt, String text) {
    if (_topic != null && prompt.topic != _topic) return false;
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
      for (final prompt in services.pack.promptsIn(services.region.value))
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
          _TopicChips(
            topics: services.pack.topics,
            script: script,
            selected: _topic,
            onSelected: (topic) => setState(() => _topic = topic),
          ),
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
      leading: Icon(topicIcon(services.pack.topic(prompt.topic)), size: 32),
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
