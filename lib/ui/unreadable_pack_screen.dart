import 'package:flutter/material.dart';

import '../app_services.dart';
import 'common.dart';

/// Says the chosen pack's recordings cannot be read, and offers the other packs.
class UnreadablePackScreen extends StatefulWidget {
  const UnreadablePackScreen({super.key, required this.unreadable, required this.open});

  final UnreadablePackException unreadable;

  /// Opens another pack in place of the unreadable one.
  final Future<void> Function(String packId) open;

  @override
  State<UnreadablePackScreen> createState() => _UnreadablePackScreenState();
}

class _UnreadablePackScreenState extends State<UnreadablePackScreen> {
  var _opening = false;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final unreadable = widget.unreadable;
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
                  onPressed: _opening ? null : () => _open(pack.id),
                  child: Text(strings.unreadablePackOpen(pack.name)),
                ),
              ),
        ],
      ),
    );
  }

  /// Opens one pack at a time, so that no collection is ever open twice.
  Future<void> _open(String packId) async {
    final strings = context.strings;
    setState(() => _opening = true);
    try {
      await widget.open(packId);
    } on Object catch (error) {
      if (mounted) context.showMessage(strings.packSwitchFailed('$error'));
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }
}
