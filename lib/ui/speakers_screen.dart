import 'package:flutter/material.dart';

import '../domain/speaker.dart';
import '../domain/speaker_id.dart';
import 'common.dart';
import 'speaker_badge.dart';
import 'register_speaker_screen.dart';

IconData scopeIcon(ConsentScope scope) => switch (scope) {
  ConsentScope.phrasebook => Icons.menu_book,
  ConsentScope.training => Icons.model_training,
  ConsentScope.share => Icons.public,
};

/// Lists speakers by number and picture, and handles registering, changing a picture and withdrawal.
class SpeakersScreen extends StatefulWidget {
  const SpeakersScreen({super.key});

  @override
  State<SpeakersScreen> createState() => _SpeakersScreenState();
}

class _SpeakersScreenState extends State<SpeakersScreen> {
  var _withdrawing = false;

  Future<void> _register() async {
    await Navigator.of(context).push(MaterialPageRoute<Speaker>(builder: (_) => const RegisterSpeakerScreen()));
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _withdraw([String? speakerId]) async {
    final services = context.services;
    final store = services.store;
    final strings = context.strings;
    final id = speakerId ?? await _askSpeakerNumber();
    if (id == null || !mounted) return;

    final speaker = store.speaker(id);
    if (speaker == null) {
      context.showMessage(strings.unknownSpeaker);
      return;
    }
    if (speaker.withdrawn) return;

    final count = store.recordings.where((recording) => recording.speaker == id).length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.delete_forever, size: 48),
        title: Text(strings.withdrawTitle),
        content: Text(strings.withdrawConfirm(id, count)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(strings.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(strings.withdraw)),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _withdrawing = true);
    try {
      await services.withdraw(id);
    } on Object catch (error) {
      if (mounted) context.showMessage(strings.withdrawFailed('$error'));
      return;
    } finally {
      if (mounted) setState(() => _withdrawing = false);
    }
    if (!mounted) return;
    context.showMessage(strings.withdrawDone(id));
  }

  Future<String?> _askSpeakerNumber() =>
      showDialog<String>(context: context, builder: (context) => const _SpeakerNumberDialog());

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final speakers = context.services.store.speakers.reversed.toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.homeSpeakers),
        actions: [
          IconButton(
            tooltip: strings.withdrawTitle,
            icon: const Icon(Icons.person_remove),
            onPressed: _withdrawing ? null : _withdraw,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _register,
        icon: const Icon(Icons.person_add),
        label: Text(strings.registerSpeaker),
      ),
      body: speakers.isEmpty
          ? Center(child: Text(strings.noSpeakers))
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: speakers.length,
              itemBuilder: (context, index) => _SpeakerTile(
                speaker: speakers[index],
                onWithdraw: _withdrawing ? null : () => _withdraw(speakers[index].id),
              ),
            ),
    );
  }
}

class _SpeakerTile extends StatelessWidget {
  const _SpeakerTile({required this.speaker, required this.onWithdraw});

  final Speaker speaker;

  /// Null while another withdrawal is running.
  final VoidCallback? onWithdraw;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final theme = Theme.of(context);
    return ListTile(
      enabled: !speaker.withdrawn,
      leading: speaker.withdrawn
          ? null
          : IconButton(
              tooltip: strings.changePicture,
              icon: SpeakerBadge(speakerId: speaker.id, radius: 24),
              onPressed: () => showSpeakerPictureSheet(context, speaker.id),
            ),
      title: Text(speaker.id, style: theme.textTheme.titleLarge?.copyWith(fontFamily: 'monospace')),
      subtitle: Text(
        speaker.withdrawn ? strings.withdrawn : '${varietyLabel(context, speaker.variety)} · ${speaker.consentedOn}',
      ),
      trailing: speaker.withdrawn
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final scope in ConsentScope.values)
                  Icon(
                    scopeIcon(scope),
                    color: speaker.allows(scope) ? null : theme.disabledColor.withValues(alpha: 0.2),
                  ),
                IconButton(tooltip: strings.withdraw, icon: const Icon(Icons.person_remove), onPressed: onWithdraw),
              ],
            ),
    );
  }
}

class _SpeakerNumberDialog extends StatefulWidget {
  const _SpeakerNumberDialog();

  @override
  State<_SpeakerNumberDialog> createState() => _SpeakerNumberDialogState();
}

class _SpeakerNumberDialogState extends State<_SpeakerNumberDialog> {
  final _controller = TextEditingController();
  String? _error;

  void _submit() {
    final id = parseSpeakerId(_controller.text);
    if (id == null) {
      setState(() => _error = context.strings.invalidSpeakerNumber);
      return;
    }
    Navigator.pop(context, id);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return AlertDialog(
      title: Text(strings.withdrawTitle),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(labelText: strings.speakerNumber, prefixText: 'spk-', errorText: _error),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(strings.cancel)),
        FilledButton(onPressed: _submit, child: Text(strings.next)),
      ],
    );
  }
}
