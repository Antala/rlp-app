import 'package:flutter/material.dart';

import '../app_services.dart';
import 'common.dart';

/// Says the chosen pack's recordings cannot be read, and offers the other packs.
class UnreadablePackScreen extends StatelessWidget {
  const UnreadablePackScreen({super.key, required this.unreadable, required this.open});

  final UnreadablePackException unreadable;

  /// Opens another pack in place of the unreadable one.
  final Future<void> Function(String packId) open;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return Scaffold(
      appBar: AppBar(title: Text(strings.unreadablePackTitle(unreadable.pack.name))),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(strings.unreadablePackBody, style: Theme.of(context).textTheme.bodyLarge),
          for (final pack in unreadable.packs)
            if (pack.id != unreadable.pack.id)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: OutlinedButton(
                  onPressed: () => _open(context, pack.id),
                  child: Text(strings.unreadablePackOpen(pack.name)),
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _open(BuildContext context, String packId) async {
    final strings = context.strings;
    try {
      await open(packId);
    } on Object catch (error) {
      if (context.mounted) context.showMessage(strings.packSwitchFailed('$error'));
    }
  }
}
