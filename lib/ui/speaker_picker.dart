import 'package:flutter/material.dart';

import '../domain/consent_policy.dart';
import '../domain/speaker.dart';
import 'common.dart';
import 'speaker_badge.dart';
import 'register_speaker_screen.dart';

/// Lists the speakers [offers] lets be picked, with a way to register a new
/// one, so nobody is recorded without consent.
class SpeakerPicker extends StatelessWidget {
  const SpeakerPicker({super.key, required this.title, required this.onPicked, this.offers = mayRecord});

  final String title;
  final ValueChanged<Speaker> onPicked;
  final bool Function(Speaker) offers;

  Future<void> _register(BuildContext context) async {
    final speaker = await Navigator.of(context)
        .push(MaterialPageRoute<Speaker>(builder: (_) => const RegisterSpeakerScreen()));
    if (speaker != null && offers(speaker)) onPicked(speaker);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final speakers = [
      for (final speaker in context.services.store.speakers.reversed)
        if (offers(speaker)) speaker,
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          icon: const Icon(Icons.person_add),
          label: Text(strings.registerSpeaker),
          onPressed: () => _register(context),
        ),
        const SizedBox(height: 8),
        for (final speaker in speakers)
          Card(
            child: ListTile(
              leading: SpeakerBadge(speakerId: speaker.id, radius: 24),
              title: Text(speaker.id, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontFamily: 'monospace')),
              subtitle: Text(varietyLabel(context, speaker.variety)),
              onTap: () => onPicked(speaker),
            ),
          ),
      ],
    );
  }
}
