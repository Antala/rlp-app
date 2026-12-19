import 'dart:async';

import 'package:flutter/material.dart';

import '../domain/consent_policy.dart';
import '../domain/recording.dart';
import '../domain/speaker.dart';
import '../domain/validation.dart';
import 'common.dart';
import 'speaker_badge.dart';
import 'speaker_picker.dart';

/// Picks the checking speaker, then steps through others' recordings.
class ValidateStartScreen extends StatefulWidget {
  const ValidateStartScreen({super.key});

  @override
  State<ValidateStartScreen> createState() => _ValidateStartScreenState();
}

class _ValidateStartScreenState extends State<ValidateStartScreen> {
  late Speaker? _validator = _recall();

  /// The speaker last chosen here, forgetting one no longer allowed.
  Speaker? _recall() {
    final services = context.services;
    unawaited(services.forgetUnallowedSpeakers());
    return services.rememberedChecker;
  }

  Future<void> _choose(Speaker validator) async {
    setState(() => _validator = validator);
    await context.services.rememberChecker(validator.id);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final validator = _validator;
    if (validator == null) {
      return Scaffold(
        appBar: AppBar(title: Text(strings.homeValidate)),
        body: SpeakerPicker(title: strings.chooseValidator, offers: mayCheck, onPicked: _choose),
      );
    }
    return _ValidateQueue(validator: validator, onChangeValidator: _changeValidator);
  }

  void _changeValidator() {
    unawaited(context.services.player.stop());
    setState(() => _validator = null);
  }
}

class _ValidateQueue extends StatefulWidget {
  const _ValidateQueue({required this.validator, required this.onChangeValidator});

  final Speaker validator;
  final VoidCallback onChangeValidator;

  @override
  State<_ValidateQueue> createState() => _ValidateQueueState();
}

class _ValidateQueueState extends State<_ValidateQueue> {
  final _correction = TextEditingController();
  var _saving = false;

  @override
  void dispose() {
    _correction.dispose();
    super.dispose();
  }

  Future<void> _judge(Recording recording, Verdict verdict) async {
    final services = context.services;
    final corrected = _correction.text.trim();
    setState(() => _saving = true);
    unawaited(services.player.stop());
    await services.store.addValidation(
      Validation(
        recording: recording.id,
        validator: widget.validator.id,
        verdict: verdict,
        correctedText: corrected.isEmpty || corrected == recording.text ? null : corrected,
      ),
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _correction.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final strings = context.strings;
    final theme = Theme.of(context);
    final queue = services.store.recordingsToValidate(widget.validator.id);
    final recording = queue.firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.homeValidate),
        actions: [
          ActionChip(
            avatar: SpeakerBadge(speakerId: widget.validator.id, radius: 12),
            label: Text(widget.validator.id),
            onPressed: widget.onChangeValidator,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: recording == null
          ? Center(child: Text(strings.nothingToValidate, style: theme.textTheme.titleLarge))
          : ListView(
              key: ValueKey(recording.id),
              padding: const EdgeInsets.all(16),
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Chip(avatar: const Icon(Icons.pending_actions), label: Text('${queue.length}')),
                ),
                if (recording.english != null)
                  Text(recording.english!, style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                Center(
                  child: PlayButton(path: services.store.audioFile(recording.id).path, size: 72, playOnShow: true),
                ),
                const SizedBox(height: 16),
                if (recording.text.isNotEmpty)
                  ScriptText(recording.text, script: recording.script, style: theme.textTheme.headlineMedium),
                const SizedBox(height: 16),
                TextField(
                  controller: _correction,
                  maxLines: 3,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontFamily: services.pack.fontFamily(recording.script),
                  ),
                  decoration: InputDecoration(labelText: strings.correctText, border: const OutlineInputBorder()),
                ),
                const SizedBox(height: 24),
                Row(
                  spacing: 16,
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.error),
                        icon: const Icon(Icons.thumb_down, size: 32),
                        label: Text(strings.verdictBad),
                        onPressed: _saving ? null : () => _judge(recording, Verdict.bad),
                      ),
                    ),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Colors.green.shade700),
                        icon: const Icon(Icons.thumb_up, size: 32),
                        label: Text(strings.verdictOk),
                        onPressed: _saving ? null : () => _judge(recording, Verdict.ok),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
