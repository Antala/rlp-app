import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../domain/calendar_date.dart';
import '../domain/consent_policy.dart';
import '../domain/speaker.dart';
import '../domain/speaker_id.dart';
import 'clip_recorder_panel.dart';
import 'common.dart';
import 'speaker_number_screen.dart';
import 'speakers_screen.dart';

/// Registers a consenting speaker under a fresh random number, then shows
/// them the number to keep. Pops with the new [Speaker], or null if cancelled.
class RegisterSpeakerScreen extends StatefulWidget {
  const RegisterSpeakerScreen({super.key, this.debug = kDebugMode});

  /// Whether this is a debug build, the only kind that may register anyone under a placeholder explanation.
  final bool debug;

  @override
  State<RegisterSpeakerScreen> createState() => _RegisterSpeakerScreenState();
}

class _RegisterSpeakerScreenState extends State<RegisterSpeakerScreen> {
  late final String _id = SpeakerIdGenerator().next(
    taken: {for (final speaker in context.services.store.speakers) speaker.id},
  );
  var _variety = 'unknown';
  final _scopes = <ConsentScope>{};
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
    final services = context.services;
    final strings = context.strings;
    setState(() => _saving = true);
    final speaker = Speaker(
      id: _id,
      variety: _variety,
      scopes: {..._scopes},
      hasConsentAudio: true,
      consentedOn: CalendarDate.today(),
      consentVersion: services.pack.consentExplanation.version,
    );
    try {
      await services.registerSpeaker(speaker, consentAudio: _consentAudio);
    } on Object catch (error) {
      if (mounted) context.showMessage(strings.saveFailed('$error'));
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    _consentAudio = null;
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SpeakerNumberScreen(id: speaker.id)));
    if (mounted) Navigator.pop(context, speaker);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final theme = Theme.of(context);
    final pack = context.services.pack;
    final varieties = [for (final language in pack.languages) language.code, 'other', 'unknown'];
    final explanation = pack.consentExplanation;
    final translation = explanation.inLanguage(_variety);
    final refused = !mayRegisterUnder(explanation, debug: widget.debug);
    return Scaffold(
      appBar: AppBar(title: Text(strings.registerSpeaker)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (explanation.placeholder) ...[
            Material(
              color: theme.colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(12),
              child: ListTile(
                leading: Icon(Icons.warning_amber, size: 32, color: theme.colorScheme.onErrorContainer),
                title: Text(
                  strings.placeholderExplanation,
                  style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.onErrorContainer),
                ),
                subtitle: refused
                    ? Text(
                        strings.placeholderRegistrationOff,
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onErrorContainer),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 16),
          ],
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
          Text(strings.consentExplanationHeading, style: theme.textTheme.titleMedium),
          Text(strings.consentExplanationFrom('${context.services.source}'), style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(translation?.text ?? explanation.english, style: theme.textTheme.bodyLarge)),
              if (translation?.audio case final audio?) ...[
                const SizedBox(width: 8),
                PlayButton(path: context.services.fileOf(audio).path, size: 48),
              ],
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
          if (_consentAudio == null)
            Text(
              strings.consentAudioRequired,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
            ),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.check),
            label: Text(strings.save),
            onPressed: !refused && _consentAudio != null && mayRegister(_scopes) && !_saving ? _save : null,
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
