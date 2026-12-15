import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';

import '../domain/calendar_date.dart';
import '../domain/consent_policy.dart';
import '../domain/recording.dart';
import '../domain/speaker.dart';
import '../domain/validation.dart';
import 'collection_store.dart';

/// What an export contains: what [outgoing] lets leave the phone, and the
/// withdrawal of every withdrawn speaker.
class ExportPlan {
  const ExportPlan._({
    required this.speakers,
    required this.recordings,
    required this.validations,
    required this.consentAudioSpeakers,
  });

  factory ExportPlan.from({
    required List<Speaker> speakers,
    required List<Recording> recordings,
    required List<Validation> validations,
  }) {
    final leaving = outgoing(speakers: speakers, recordings: recordings, validations: validations);
    final leavingIds = {for (final speaker in leaving.speakers) speaker.id};
    return ExportPlan._(
      speakers: [
        for (final speaker in speakers)
          if (speaker.withdrawn) speaker.withdraw() else if (leavingIds.contains(speaker.id)) speaker,
      ],
      recordings: leaving.recordings,
      validations: leaving.validations,
      consentAudioSpeakers: [
        for (final speaker in leaving.speakers)
          if (speaker.hasConsentAudio) speaker.id,
      ],
    );
  }

  /// The speakers exported, withdrawn ones included so their withdrawal is passed on.
  final List<Speaker> speakers;
  final List<Recording> recordings;
  final List<Validation> validations;
  final List<String> consentAudioSpeakers;
}

/// Writes the collection in [store] to [destination] as an export zip.
///
/// Every entry is stamped with midnight on [on], so the zip carries no
/// recording times.
Future<void> writeExport(CollectionStore store, File destination, {required CalendarDate on}) async {
  final plan = ExportPlan.from(speakers: store.speakers, recordings: store.recordings, validations: store.validations);
  final encoder = ZipFileEncoder()..create(destination.path, modified: on.midnight);
  try {
    encoder.addArchiveFile(_text(CollectionStore.manifestFileName, plan.recordings));
    encoder.addArchiveFile(_text(CollectionStore.speakersFileName, plan.speakers));
    encoder.addArchiveFile(_text(CollectionStore.validationsFileName, plan.validations));
    for (final recording in plan.recordings) {
      await encoder.addFile(store.audioFile(recording.id), recording.audioPath);
    }
    for (final speakerId in plan.consentAudioSpeakers) {
      await encoder.addFile(store.consentAudioFile(speakerId), 'consent/$speakerId.wav');
    }
  } finally {
    await encoder.close();
  }
}

ArchiveFile _text(String name, Iterable<Object> items) => ArchiveFile.bytes(name, utf8.encode(encodeJsonLines(items)));
