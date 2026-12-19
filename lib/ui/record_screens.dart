import 'dart:async';

import 'package:flutter/material.dart';

import '../app_services.dart';
import '../domain/language_pack.dart';
import '../domain/phrase_text.dart';
import '../domain/prompt_search.dart';
import '../domain/record_cue.dart';
import '../domain/recording_progress.dart';
import '../domain/recording.dart';
import '../domain/speaker.dart';
import 'common.dart';
import 'speaker_badge.dart';
import 'milestone_celebration.dart';
import 'record_clip_screen.dart';
import 'speaker_picker.dart';

/// Picks who is speaking, then what kind of recording to make.
class RecordStartScreen extends StatefulWidget {
  const RecordStartScreen({super.key});

  @override
  State<RecordStartScreen> createState() => _RecordStartScreenState();
}

class _RecordStartScreenState extends State<RecordStartScreen> {
  late Speaker? _speaker = _recall();
  late AppServices _services;

  /// The speaker last chosen here, forgetting one no longer allowed, and asking again whenever they are forgotten.
  Speaker? _recall() {
    _services = context.services;
    unawaited(_services.forgetUnallowedSpeakers());
    _services.recorderChanges.addListener(_askIfForgotten);
    return _services.rememberedRecorder;
  }

  @override
  void dispose() {
    _services.recorderChanges.removeListener(_askIfForgotten);
    super.dispose();
  }

  void _askIfForgotten() {
    if (_services.rememberedRecorder == null) _askWhoIsSpeaking();
  }

  void _choose(Speaker speaker) {
    context.services.rememberRecorder(speaker.id);
    setState(() => _speaker = speaker);
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) setState(() {});
  }

  void _changeSpeaker() {
    _services.forgetRecorder();
    _askWhoIsSpeaking();
  }

  /// Closes every screen opened from here and asks who is speaking.
  void _askWhoIsSpeaking() {
    if (_speaker == null) return;
    final here = ModalRoute.of(context);
    Navigator.of(context).popUntil((route) => route == here);
    setState(() => _speaker = null);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final speaker = _speaker;
    if (speaker == null) {
      return Scaffold(
        appBar: AppBar(title: Text(strings.homeRecord)),
        body: SpeakerPicker(title: strings.chooseSpeaker, onPicked: _choose),
      );
    }
    final recorded = _recordedBy(context, speaker.id).length;
    final total = context.services.pack.promptsIn(context.services.region.value).length;
    final modes = [
      (
        Icons.translate,
        strings.modePhrase,
        () => _open(PromptPickerScreen(speaker: speaker, onChangeSpeaker: _changeSpeaker)),
      ),
      (
        Icons.chrome_reader_mode,
        strings.modeRead,
        () => _open(ReadingPickerScreen(speaker: speaker, onChangeSpeaker: _changeSpeaker)),
      ),
      (
        Icons.edit_note,
        strings.modeTranslate,
        () => _open(TranslateEntryScreen(speaker: speaker, onChangeSpeaker: _changeSpeaker)),
      ),
      (
        Icons.record_voice_over,
        strings.modeFree,
        () => _open(
          RecordClipScreen(
            speaker: speaker,
            cue: const RecordCue(mode: RecordingMode.free),
            onChangeSpeaker: _changeSpeaker,
          ),
        ),
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.chooseMode),
        actions: [
          ActionChip(
            avatar: SpeakerBadge(speakerId: speaker.id, radius: 12),
            label: Text(speaker.id),
            onPressed: _changeSpeaker,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          _ProgressSummary(done: recorded, total: total),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: _Badges(done: recorded, total: total),
          ),
          Expanded(
            child: GridView.count(
              crossAxisCount: 2,
              padding: const EdgeInsets.all(12),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              children: [for (final (icon, label, onTap) in modes) BigTile(icon: icon, label: label, onTap: onTap)],
            ),
          ),
        ],
      ),
    );
  }
}

/// The prompts offered in the chosen country that [speakerId] has recorded.
Set<String> _recordedBy(BuildContext context, String speakerId) {
  final services = context.services;
  final offered = {for (final prompt in services.pack.promptsIn(services.region.value)) prompt.id};
  return promptsRecordedBy(speakerId, services.store.recordings, offered);
}

/// How many of the prompts one speaker has recorded, in words and as a bar.
class _ProgressSummary extends StatelessWidget {
  const _ProgressSummary({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Text(context.strings.recordedProgress(done, total)),
          LinearProgressIndicator(value: total == 0 ? 0 : done / total),
        ],
      ),
    );
  }
}

/// A badge for each milestone, lit once one speaker's count reaches it.
class _Badges extends StatelessWidget {
  const _Badges({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final milestones = milestonesFor(total);
    final symbols = context.services.pack.badgeSymbols(milestones.length);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (index, milestone) in milestones.indexed)
          _Badge(
            symbol: symbols[index],
            earned: done >= milestone,
            label: milestone == total ? strings.badgeAll : '$milestone',
            tooltip: switch ((milestone == total, done >= milestone)) {
              (true, true) => strings.badgeAllEarned(milestone),
              (true, false) => strings.badgeAllNotYet(milestone),
              (false, true) => strings.badgeEarned(milestone),
              (false, false) => strings.badgeNotYet(milestone),
            },
          ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.symbol, required this.earned, required this.label, required this.tooltip});

  final PackPicture? symbol;
  final bool earned;
  final String label;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colours = theme.colorScheme;
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        label: tooltip,
        excludeSemantics: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (earned)
              EarnedBadge(symbol: symbol, radius: 20)
            else
              CircleAvatar(
                radius: 20,
                backgroundColor: colours.surfaceContainerHighest,
                child: Icon(Icons.lock_outline, color: colours.outline),
              ),
            Text(label, style: theme.textTheme.labelSmall?.copyWith(color: earned ? null : colours.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

/// Lists the pack's English prompts, ticking those this speaker has said.
class PromptPickerScreen extends StatefulWidget {
  const PromptPickerScreen({super.key, required this.speaker, required this.onChangeSpeaker});

  final Speaker speaker;

  /// Called when the speaker is tapped on a recording screen opened from here.
  final VoidCallback onChangeSpeaker;

  @override
  State<PromptPickerScreen> createState() => _PromptPickerScreenState();
}

class _PromptPickerScreenState extends State<PromptPickerScreen> {
  String? _topic;
  var _query = '';

  Set<String> _recorded() => _recordedBy(context, widget.speaker.id);

  /// The prompts the list shows, narrowed by its topic and search.
  List<Prompt> _shown() {
    final services = context.services;
    final script = services.script.value;
    return [
      for (final prompt in services.pack.promptsIn(services.region.value))
        if ((_topic == null || prompt.topic == _topic) && matchesSearch(prompt, prompt.textIn(script), _query)) prompt,
    ];
  }

  /// Records [first], then each next phrase the list shows that this speaker
  /// has not recorded, until one is left unsaved or none is left.
  Future<void> _record(Prompt first) async {
    Prompt? prompt = first;
    while (prompt != null && await _recordOne(prompt) && mounted) {
      prompt = _nextAfter(prompt);
    }
  }

  /// The next prompt the list shows after [prompt] that this speaker has not recorded; null when none is left.
  Prompt? _nextAfter(Prompt prompt) {
    final shown = _shown();
    final nextId = nextUnrecorded([for (final each in shown) each.id], after: prompt.id, recorded: _recorded());
    return shown.where((each) => each.id == nextId).firstOrNull;
  }

  /// Records [prompt] and celebrates any milestone the save crosses; true once it is saved.
  Future<bool> _recordOne(Prompt prompt) async {
    final before = _recorded().length;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => RecordClipScreen(
          speaker: widget.speaker,
          cue: RecordCue(mode: RecordingMode.phrase, english: prompt.english, promptId: prompt.id),
          offersBackToList: true,
          onChangeSpeaker: widget.onChangeSpeaker,
        ),
      ),
    );
    if (!mounted) return false;
    setState(() {});
    await _celebrateFrom(before);
    return saved ?? false;
  }

  /// Celebrates the milestone, if any, that this speaker crossed since having recorded [before] prompts.
  Future<void> _celebrateFrom(int before) async {
    final total = context.services.pack.promptsIn(context.services.region.value).length;
    final milestone = milestoneBetween(before: before, after: _recorded().length, total: total);
    if (milestone == null) return;
    // Clear any message showing, as the celebration also confirms the save.
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final milestones = milestonesFor(total);
    final symbol = context.services.pack.badgeSymbols(milestones.length)[milestones.indexOf(milestone)];
    await celebrateMilestone(context, milestone, symbol: symbol);
  }

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final said = _recorded();
    final total = services.pack.promptsIn(services.region.value).length;
    final prompts = _shown();
    return Scaffold(
      appBar: AppBar(title: Text(context.strings.modePhrase)),
      body: Column(
        children: [
          _ProgressSummary(done: said.length, total: total),
          PromptFilterBar(
            topics: services.pack.topics,
            selectedTopic: _topic,
            onSearch: (query) => setState(() => _query = query),
            onTopic: (topic) => setState(() => _topic = topic),
          ),
          if (prompts.isEmpty)
            Expanded(child: Center(child: Text(context.strings.noMatches)))
          else
            Expanded(
              child: ListView.separated(
                itemCount: prompts.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final prompt = prompts[index];
                  return ListTile(
                    leading: Icon(topicIcon(context.services.pack.topic(prompt.topic)), size: 32),
                    title: Text(prompt.english, style: Theme.of(context).textTheme.titleMedium),
                    trailing: said.contains(prompt.id)
                        ? const Icon(Icons.check_circle, color: Colors.green)
                        : const Icon(Icons.mic),
                    onTap: () => _record(prompt),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// Lists texts in the chosen script for the speaker to read aloud.
class ReadingPickerScreen extends StatelessWidget {
  const ReadingPickerScreen({super.key, required this.speaker, required this.onChangeSpeaker});

  final Speaker speaker;

  /// Called when the speaker is tapped on a recording screen opened from here.
  final VoidCallback onChangeSpeaker;

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final script = services.script.value;
    final texts = readingTexts(
      pack: services.pack,
      script: script,
      recordings: services.store.checkedRecordings,
      speakers: services.store.speakersById,
    );
    return Scaffold(
      appBar: AppBar(title: Text(context.strings.modeRead)),
      body: texts.isEmpty
          ? Center(child: Text(context.strings.nothingToRead(services.pack.script(script).name)))
          : ListView.separated(
              itemCount: texts.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final text = texts[index];
                return ListTile(
                  title: ScriptText(text.text, script: script, style: Theme.of(context).textTheme.headlineSmall),
                  subtitle: text.english == null ? null : Text(text.english!),
                  trailing: const Icon(Icons.mic),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => RecordClipScreen(
                        speaker: speaker,
                        cue: RecordCue(
                          mode: RecordingMode.read,
                          english: text.english,
                          promptId: text.promptId,
                          text: text.text,
                        ),
                        onChangeSpeaker: onChangeSpeaker,
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

/// Takes an English sentence that is not in the pack, for the speaker to say.
class TranslateEntryScreen extends StatefulWidget {
  const TranslateEntryScreen({super.key, required this.speaker, required this.onChangeSpeaker});

  final Speaker speaker;

  /// Called when the speaker is tapped on the recording screen opened from here.
  final VoidCallback onChangeSpeaker;

  @override
  State<TranslateEntryScreen> createState() => _TranslateEntryScreenState();
}

class _TranslateEntryScreenState extends State<TranslateEntryScreen> {
  final _english = TextEditingController();

  @override
  void dispose() {
    _english.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    final english = _english.text.trim();
    if (english.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecordClipScreen(
          speaker: widget.speaker,
          cue: RecordCue(mode: RecordingMode.translate, english: english),
          onChangeSpeaker: widget.onChangeSpeaker,
        ),
      ),
    );
    _english.clear();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return Scaffold(
      appBar: AppBar(title: Text(strings.modeTranslate)),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _english,
              autofocus: true,
              maxLines: 3,
              style: Theme.of(context).textTheme.titleLarge,
              decoration: InputDecoration(labelText: strings.englishSentence, border: const OutlineInputBorder()),
              onSubmitted: (_) => _next(),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(icon: const Icon(Icons.mic), label: Text(strings.next), onPressed: _next),
          ],
        ),
      ),
    );
  }
}
