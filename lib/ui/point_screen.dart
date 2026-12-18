import 'package:flutter/material.dart';

import '../domain/consent_policy.dart';
import '../domain/language_pack.dart';
import '../domain/phrase_text.dart';
import '../domain/prompt_search.dart';
import '../domain/recording.dart';
import 'common.dart';

/// Pictures to point at when words fail, grouped by topic.
class PointScreen extends StatefulWidget {
  const PointScreen({super.key});

  @override
  State<PointScreen> createState() => _PointScreenState();
}

class _PointScreenState extends State<PointScreen> {
  String? _topic;
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final script = services.script.value;
    final pictured = [
      for (final prompt in services.pack.promptsIn(services.region.value))
        if (prompt.picture != null) prompt,
    ];
    final topics = [
      for (final topic in services.pack.topics)
        if (pictured.any((prompt) => prompt.topic == topic.id)) topic,
    ];
    final shown = [
      for (final prompt in pictured)
        if ((_topic == null || prompt.topic == _topic) && matchesSearch(prompt, prompt.textIn(script), _query)) prompt,
    ];
    final sections = [
      for (final topic in topics)
        if (shown.any((prompt) => prompt.topic == topic.id))
          (
            topic: topic,
            prompts: [
              for (final prompt in shown)
                if (prompt.topic == topic.id) prompt,
            ],
          ),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(context.strings.homePoint)),
      body: Column(
        children: [
          PromptFilterBar(
            topics: topics,
            selectedTopic: _topic,
            onSearch: (query) => setState(() => _query = query),
            onTopic: (topic) => setState(() => _topic = topic),
          ),
          if (sections.isEmpty)
            Expanded(child: Center(child: Text(context.strings.noMatches)))
          else
            Expanded(
              child: CustomScrollView(
                slivers: [
                  for (final section in sections) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                        child: Text(section.topic.english, style: Theme.of(context).textTheme.titleMedium),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      sliver: SliverGrid.extent(
                        maxCrossAxisExtent: 104,
                        mainAxisSpacing: 4,
                        crossAxisSpacing: 4,
                        children: [for (final prompt in section.prompts) _PictureTile(prompt: prompt)],
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PictureTile extends StatelessWidget {
  const _PictureTile({required this.prompt});

  final Prompt prompt;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: ValueKey(prompt.id),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _PointedScreen(prompt: prompt))),
        child: _Picture(prompt: prompt, fit: BoxFit.cover),
      ),
    );
  }
}

/// One picture shown large with its phrase, to hold up to the person being spoken to.
class _PointedScreen extends StatelessWidget {
  const _PointedScreen({required this.prompt});

  final Prompt prompt;

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final script = services.script.value;
    final recordings = phrasebookRecordings(
      promptId: prompt.id,
      recordings: services.store.checkedRecordings,
      speakers: services.store.speakersById,
    );
    final text = phraseText(prompt, script, recordings);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          SizedBox(
            height: 320,
            child: ExcludeSemantics(
              child: _Picture(prompt: prompt, fit: BoxFit.contain),
            ),
          ),
          const SizedBox(height: 24),
          Text(prompt.english, style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          if (text.isEmpty)
            Text(
              context.strings.noText,
              style: TextStyle(color: theme.disabledColor),
              textAlign: TextAlign.center,
            )
          else
            Center(
              child: ScriptText(text, script: script, style: theme.textTheme.displaySmall),
            ),
          const SizedBox(height: 24),
          Center(child: _Playback(recordings: recordings)),
        ],
      ),
    );
  }
}

/// A prompt's picture, labelled with its English.
class _Picture extends StatelessWidget {
  const _Picture({required this.prompt, required this.fit});

  final Prompt prompt;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => PackPictureImage(prompt.picture!, fit: fit, semanticLabel: prompt.english);
}

class _Playback extends StatelessWidget {
  const _Playback({required this.recordings});

  final List<Recording> recordings;

  @override
  Widget build(BuildContext context) {
    if (recordings.isEmpty) {
      return Icon(
        Icons.volume_off,
        size: 48,
        color: Theme.of(context).disabledColor,
        semanticLabel: context.strings.noRecordingYet,
      );
    }
    return PlayButton(path: context.services.store.audioFile(recordings.first.id).path);
  }
}
