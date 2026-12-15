import 'package:flutter/material.dart';

import 'common.dart';

/// Shows a newly registered speaker their number, large, for them to keep. Pops when they are done.
class SpeakerNumberScreen extends StatelessWidget {
  const SpeakerNumberScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.speakerNumber), automaticallyImplyLeading: false),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(strings.keepNumberTitle, style: theme.textTheme.headlineMedium, textAlign: TextAlign.center),
              const Spacer(),
              FittedBox(
                child: Text(
                  id,
                  style: theme.textTheme.displayLarge?.copyWith(fontFamily: 'monospace', fontWeight: FontWeight.bold),
                ),
              ),
              const Spacer(),
              Text(strings.keepNumberBody, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton.icon(
                icon: const Icon(Icons.check),
                label: Text(strings.done),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
