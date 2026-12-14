import 'dart:io';

import 'package:flutter/material.dart';

import '../domain/calendar_date.dart';
import '../domain/consent_policy.dart';
import '../domain/speaker.dart';
import '../domain/speaker_id.dart';
import 'clip_recorder_panel.dart';
import 'common.dart';
import 'speakers_screen.dart';

/// Registers a consenting speaker under a fresh random number. Pops with the
/// new [Speaker], or null if cancelled.
class RegisterSpeakerScreen extends StatefulWidget {
  const RegisterSpeakerScreen({super.key});

  @override
  State<RegisterSpeakerScreen> createState() => _RegisterSpeakerScreenState();
}

class _RegisterSpeakerScreenState extends State<RegisterSpeakerScreen> {
  late final String _id = SpeakerIdGenerator().next(
    taken: {for (final speaker in context.services.store.speakers) speaker.id},
  );
  var _variety = 'unknown';
  final _scopes = <ConsentScope>{};
  var _formSigned = false;
  File? _consentAudio;
  var _saving = false;

  /// Deletes spoken consent that was recorded but never saved.
  @override
  void dispose() {
    final clip = _consentAudio;
    if (clip != null && clip.existsSync()) {
      clip.deleteSync();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final store = context.services.store;
    final strings = context.strings;
    setState(() => _saving = true);
    final speaker = Speaker(
      id: _id,
      variety: _variety,
      scopes: {..._scopes},
      hasConsentAudio: _consentAudio != null,
      consentedOn: CalendarDate.today(),
    );
    try {
      await store.registerSpeaker(speaker, consentAudio: _consentAudio);
    } on Object catch (error) {
      if (mounted) context.showMessage(strings.saveFailed('$error'));
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    _consentAudio = null;
    if (mounted) Navigator.pop(context, speaker);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final theme = Theme.of(context);
    final varieties = [for (final language in context.services.pack.languages) language.code, 'other', 'unknown'];
    return Scaffold(
      appBar: AppBar(title: Text(strings.registerSpeaker)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card.outlined(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(strings.speakerNumber, style: theme.textTheme.titleMedium),
                  SelectableText(
                    _id,
                    style: theme.textTheme.displayMedium?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.edit_document, size: 32),
                      const SizedBox(width: 8),
                      Expanded(child: Text(strings.writeIdOnForm)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(strings.varietyHeading, style: theme.textTheme.titleMedium),
          Wrap(
            spacing: 8,
            children: [
              for (final variety in varieties)
                ChoiceChip(
                  label: Text(varietyLabel(context, variety)),
                  selected: _variety == variety,
                  onSelected: (_) => setState(() => _variety = variety),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(strings.scopesHeading, style: theme.textTheme.titleMedium),
          for (final scope in ConsentScope.values)
            CheckboxListTile(
              secondary: Icon(scopeIcon(scope), size: 32),
              title: Text(_scopeLabel(context, scope)),
              value: _scopes.contains(scope),
              onChanged: (checked) => setState(() => checked! ? _scopes.add(scope) : _scopes.remove(scope)),
            ),
          if (!mayRegister(_scopes))
            Text(strings.scopesRequired, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error)),
          const SizedBox(height: 16),
          Text(strings.consentAudioHeading, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          ClipRecorderPanel(onChanged: (clip) => setState(() => _consentAudio = clip)),
          const Divider(height: 32),
          CheckboxListTile(
            secondary: const Icon(Icons.assignment_turned_in, size: 32),
            title: Text(strings.formSignedConfirm),
            value: _formSigned,
            onChanged: (checked) => setState(() => _formSigned = checked!),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.check),
            label: Text(strings.save),
            onPressed: _formSigned && mayRegister(_scopes) && !_saving ? _save : null,
          ),
        ],
      ),
    );
  }
}

String _scopeLabel(BuildContext context, ConsentScope scope) => switch (scope) {
  ConsentScope.phrasebook => context.strings.scopePhrasebook,
  ConsentScope.training => context.strings.scopeTraining,
  ConsentScope.share => context.strings.scopeShare,
};
