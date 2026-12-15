import 'package:flutter/material.dart';

import 'common.dart';
import 'speaker_badge.dart';

/// Shows a newly registered speaker their number, large, for them to keep,
/// and lets them choose the picture shown beside it. Pops when they are done.
class SpeakerNumberScreen extends StatelessWidget {
  const SpeakerNumberScreen({super.key, required this.id});

  final String id;

  /// Keeps the picture shown, so that it stays the speaker's whoever registers or withdraws later.
  Future<void> _done(BuildContext context) async {
    final services = context.services;
    final navigator = Navigator.of(context);
    if (!services.pictures.chosen.containsKey(id)) {
      if (services.speakerPictures[id] case final shown?) await services.pictures.choose(id, shown);
    }
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.speakerNumber), automaticallyImplyLeading: false),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(strings.keepNumberTitle, style: theme.textTheme.headlineMedium, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            Row(
              spacing: 16,
              children: [
                SpeakerBadge(speakerId: id, radius: 40),
                Expanded(
                  child: FittedBox(
                    child: Text(
                      id,
                      style: theme.textTheme.displayLarge?.copyWith(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(strings.keepNumberBody, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            Text(strings.choosePicture, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            SpeakerPictureChooser(speakerId: id),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.check),
              label: Text(strings.done),
              onPressed: () => _done(context),
            ),
          ],
        ),
      ),
    );
  }
}
