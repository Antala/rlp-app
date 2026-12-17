import 'package:flutter/material.dart';

import '../app_services.dart';
import '../data/backend_link.dart';
import '../data/sync_ledger.dart';
import '../domain/language_pack.dart';
import '../domain/recording.dart';
import 'common.dart';
import 'speaker_badge.dart';

/// Shows what the server holds of each recording, and uploads on request.
class UploadsScreen extends StatelessWidget {
  const UploadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final strings = context.strings;
    final link = services.link;
    final unreadable = ServicesScope.unreadablePacksOf(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.homeUploads)),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          services.store.revision,
          services.ledger.revision,
          link.status,
          services.uploader.sending,
          unreadable,
        ]),
        builder: (context, _) {
          final recordings = services.store.recordings.reversed.toList();
          final statuses = [
            for (final recording in recordings)
              services.ledger.recordingStatus(recording, services.store.speaker(recording.speaker)),
          ];
          int counted(UploadState state) => statuses.where((status) => status.state == state).length;
          final joined = link.status.value == LinkStatus.joined;
          final sending = services.uploader.sending.value;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    Text(switch (link.status.value) {
                      LinkStatus.notJoined => strings.serverNotJoined,
                      LinkStatus.joined => strings.serverJoined(link.server!.host),
                      LinkStatus.revoked => strings.serverRevoked(link.server!.host),
                    }),
                    for (final packId in unreadable.value)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.error_outline),
                        title: Text(strings.uploadsUnreadablePack(_packName(services.packs, packId))),
                      ),
                    Wrap(
                      spacing: 8,
                      children: [
                        Chip(
                          avatar: Icon(_icons[UploadState.waiting]),
                          label: Text(strings.uploadsWaiting(counted(UploadState.waiting))),
                        ),
                        Chip(
                          avatar: Icon(_icons[UploadState.uploaded]),
                          label: Text(strings.uploadsUploaded(counted(UploadState.uploaded))),
                        ),
                        Chip(
                          avatar: Icon(_icons[UploadState.refused]),
                          label: Text(strings.uploadsRefused(counted(UploadState.refused))),
                        ),
                        Chip(
                          avatar: Icon(_icons[UploadState.staysOnPhone]),
                          label: Text(strings.uploadsStayOnPhone(counted(UploadState.staysOnPhone))),
                        ),
                      ],
                    ),
                    if (sending) const LinearProgressIndicator(),
                    FilledButton.icon(
                      icon: const Icon(Icons.cloud_upload),
                      label: Text(strings.uploadsNow),
                      onPressed: joined && !sending ? services.uploader.uploadSoon : null,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: recordings.isEmpty
                    ? Center(child: Text(strings.uploadsEmpty))
                    : ListView.builder(
                        itemCount: recordings.length,
                        itemBuilder: (context, index) => _RecordingTile(recordings[index], statuses[index]),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

String _packName(List<LanguagePack> packs, String packId) =>
    packs.where((pack) => pack.id == packId).firstOrNull?.name ?? packId;

const _icons = {
  UploadState.waiting: Icons.schedule,
  UploadState.uploaded: Icons.cloud_done,
  UploadState.refused: Icons.block,
  UploadState.staysOnPhone: Icons.phone_android,
};

class _RecordingTile extends StatelessWidget {
  const _RecordingTile(this.recording, this.status);

  final Recording recording;
  final ({UploadState state, String? reason}) status;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return ListTile(
      leading: Icon(_icons[status.state]),
      title: Text(recording.english ?? _modeName(context, recording.mode)),
      subtitle: Row(
        spacing: 6,
        children: [
          SpeakerBadge(speakerId: recording.speaker, radius: 10),
          Flexible(
            child: Text(switch ((status.state, status.reason)) {
              (UploadState.staysOnPhone, _) => strings.uploadsStaysOnPhone(recording.speaker),
              (_, null) => recording.speaker,
              (_, final reason?) => strings.uploadsRefusedBecause(recording.speaker, _refusalText(context, reason)),
            }),
          ),
        ],
      ),
    );
  }
}

String _modeName(BuildContext context, RecordingMode mode) => switch (mode) {
  RecordingMode.phrase => context.strings.modePhrase,
  RecordingMode.read => context.strings.modeRead,
  RecordingMode.translate => context.strings.modeTranslate,
  RecordingMode.free => context.strings.modeFree,
};

/// Puts the server's refusal code, from the device API's status table, in words.
String _refusalText(BuildContext context, String code) => switch (code) {
  'owned_elsewhere' => context.strings.refusalOwnedElsewhere,
  'consent_refused' => context.strings.refusalConsent,
  'invalid_audio' || 'missing_audio' => context.strings.refusalAudio,
  'too_large' => context.strings.refusalTooLarge,
  'immutable' => context.strings.refusalImmutable,
  _ => context.strings.refusalOther(code),
};
