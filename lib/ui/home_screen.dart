import 'package:flutter/material.dart';

import '../data/backend_link.dart';
import '../data/sync_ledger.dart';
import 'common.dart';
import 'phrasebook_screen.dart';
import 'point_screen.dart';
import 'record_screens.dart';
import 'uploads_screen.dart';
import 'validate_screen.dart';
import 'volunteer_screen.dart';

void _open(BuildContext context, Widget screen) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final tiles = [
      (Icons.menu_book, strings.homePhrasebook, const PhrasebookScreen()),
      if (context.services.pack.prompts.any((prompt) => prompt.picture != null))
        (Icons.touch_app, strings.homePoint, const PointScreen()),
      (Icons.mic, strings.homeRecord, const RecordStartScreen()),
      (Icons.fact_check, strings.homeValidate, const ValidateStartScreen()),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(context.services.pack.name)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: GridView.count(
              crossAxisCount: MediaQuery.sizeOf(context).width > 600 ? 3 : 2,
              padding: const EdgeInsets.all(12),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              children: [
                for (final (icon, label, screen) in tiles)
                  BigTile(icon: icon, label: label, onTap: () => _open(context, screen)),
              ],
            ),
          ),
          const _UploadStatus(),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.settings),
              label: Text(strings.homeVolunteers),
              onPressed: () => _open(context, const VolunteerScreen()),
            ),
          ),
        ],
      ),
    );
  }
}

/// Says whether this language's recordings have reached its server, once it has joined one.
class _UploadStatus extends StatelessWidget {
  const _UploadStatus();

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final strings = context.strings;
    return ListenableBuilder(
      listenable: Listenable.merge([services.store.revision, services.ledger.revision, services.link.status]),
      builder: (context, _) {
        final linkStatus = services.link.status.value;
        if (linkStatus == LinkStatus.notJoined) return const SizedBox.shrink();

        final states = [
          for (final recording in services.store.recordings)
            services.ledger.recordingStatus(recording, services.store.speaker(recording.speaker)).state,
        ];
        int counted(UploadState state) => states.where((each) => each == state).length;
        final refused = counted(UploadState.refused);
        final waiting = counted(UploadState.waiting);
        final (icon, text) = switch (linkStatus) {
          LinkStatus.revoked => (Icons.error_outline, strings.homeUploadsRevoked),
          _ when refused > 0 => (Icons.block, strings.homeUploadsRefused(refused)),
          _ when waiting > 0 => (Icons.schedule, strings.homeUploadsWaiting(waiting)),
          _ => (Icons.cloud_done, strings.homeUploadsAllSent),
        };
        return ListTile(
          key: const ValueKey('upload-status'),
          leading: Icon(icon),
          title: Text(text),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _open(context, const UploadsScreen()),
        );
      },
    );
  }
}
