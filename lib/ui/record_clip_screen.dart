import 'dart:io';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../domain/calendar_date.dart';
import '../domain/record_cue.dart';
import '../domain/recording.dart';
import '../domain/speaker.dart';
import '../domain/wav.dart';
import 'clip_recorder_panel.dart';
import 'common.dart';
import 'speaker_badge.dart';

/// Shows the cue, records one clip, takes optional text and saves it.
///
/// Pops with true once the clip is saved, and with null when left unsaved.
class RecordClipScreen extends StatefulWidget {
  const RecordClipScreen({
    super.key,
    required this.speaker,
    required this.cue,
    required this.onChangeSpeaker,
    this.offersBackToList = false,
  });

  final Speaker speaker;
  final RecordCue cue;

  /// Called when the speaker is tapped, to choose someone else.
  final VoidCallback onChangeSpeaker;

  /// Whether to show a button that leaves for the list without saving.
  final bool offersBackToList;

  @override
  State<RecordClipScreen> createState() => _RecordClipScreenState();
}

class _RecordClipScreenState extends State<RecordClipScreen> {
  final _text = TextEditingController();
  File? _clip;
  var _busy = false;
  var _transcribed = false;

  bool get _takesText => widget.cue.mode != RecordingMode.read;

  @override
  void dispose() {
    _text.dispose();
    final clip = _clip;
    if (clip != null && clip.existsSync()) {
      clip.deleteSync();
    }
    super.dispose();
  }

  Future<void> _transcribe() async {
    final installed = context.services.installedTranscriber;
    final clip = _clip;
    if (installed == null || clip == null) return;
    final strings = context.strings;
    setState(() => _busy = true);
    try {
      final text = await installed.transcriber.transcribe(clip.path);
      if (!mounted) return;
      _text.text = text;
      _transcribed = true;
    } on Exception catch (error) {
      if (mounted) context.showMessage(strings.transcribeFailed('$error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final clip = _clip;
    if (clip == null) return;
    final services = context.services;
    final strings = context.strings;
    setState(() => _busy = true);
    try {
      final recording = widget.cue.toRecording(
        id: const Uuid().v4(),
        speaker: widget.speaker,
        packLanguageCodes: services.pack.languageCodes,
        script: services.script.value,
        typedText: _text.text,
        durationSeconds: WavInfo.parse(await clip.readAsBytes()).durationSeconds,
        recordedOn: CalendarDate.today(),
      );
      await services.store.addRecording(recording, clip);
    } on Object catch (error) {
      if (mounted) context.showMessage(strings.saveFailed('$error'));
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    _clip = null;
    if (!mounted) return;
    context.showMessage(strings.saved);
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final strings = context.strings;
    final theme = Theme.of(context);
    final script = services.script.value;
    final installed = services.installedTranscriber;
    final cue = widget.cue;
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (cue.english != null)
            Text(cue.english!, style: theme.textTheme.headlineMedium, textAlign: TextAlign.center),
          if (cue.text != null) ScriptText(cue.text!, script: script, style: theme.textTheme.displaySmall),
          const SizedBox(height: 24),
          Center(
            child: Tooltip(
              message: strings.changeSpeaker,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _busy ? null : widget.onChangeSpeaker,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 16,
                    children: [
                      SpeakerBadge(speakerId: widget.speaker.id, radius: 40),
                      Text(widget.speaker.id, style: theme.textTheme.headlineLarge),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          ClipRecorderPanel(
            onChanged: (clip) => setState(() {
              _clip = clip;
              _transcribed = false;
            }),
          ),
          const SizedBox(height: 24),
          if (_takesText) ...[
            TextField(
              controller: _text,
              maxLines: 3,
              style: theme.textTheme.headlineSmall?.copyWith(fontFamily: services.pack.fontFamily(script)),
              decoration: InputDecoration(
                labelText: strings.textLabel(services.pack.script(script).name),
                border: const OutlineInputBorder(),
                helperText: _transcribed && installed != null
                    ? strings.transcribeNote(installed.model.languages.map(services.pack.languageName).join(', '))
                    : null,
                helperMaxLines: 2,
              ),
            ),
            if (installed != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.auto_awesome),
                label: Text(strings.transcribe),
                onPressed: _clip != null && !_busy ? _transcribe : null,
              ),
            ],
          ],
          const SizedBox(height: 16),
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 8),
          FilledButton.icon(
            icon: const Icon(Icons.save),
            label: Text(strings.save),
            onPressed: _clip != null && !_busy ? _save : null,
          ),
          if (widget.offersBackToList) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              icon: const Icon(Icons.list),
              label: Text(strings.backToList),
              onPressed: _busy ? null : () => Navigator.pop(context),
            ),
          ],
        ],
      ),
    );
  }
}
