import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'consent_policy.dart';
import 'recording.dart';
import 'speaker.dart';
import 'validation.dart';

/// One thing the server must hold for the collection to be uploaded.
sealed class UploadItem {
  const UploadItem();

  /// Names the item uniquely in the collection.
  String get key;

  /// Changes whenever what would be sent changes.
  String get digest;

  /// The speaker a `410` on this item says has withdrawn.
  String get speakerId;

  /// The item the server must hold first, when it answers with [code], or null.
  String? parentKey(String code);
}

class SpeakerUpload extends UploadItem {
  const SpeakerUpload(this.speaker);

  final Speaker speaker;

  @override
  String get key => speakerKey(speaker.id);

  @override
  String get digest => _rowDigest(speaker.toJson());

  @override
  String get speakerId => speaker.id;

  @override
  String? parentKey(String code) => null;
}

class RecordingUpload extends UploadItem {
  const RecordingUpload(this.recording);

  final Recording recording;

  @override
  String get key => recordingKey(recording.id);

  @override
  String get digest => _rowDigest(recording.toJson());

  @override
  String get speakerId => recording.speaker;

  @override
  String? parentKey(String code) => code == 'speaker_unknown' ? speakerKey(recording.speaker) : null;
}

/// A recording's audio, which never changes once recorded.
class RecordingAudioUpload extends UploadItem {
  const RecordingAudioUpload(this.recording);

  final Recording recording;

  @override
  String get key => '${recordingKey(recording.id)}/audio';

  @override
  String get digest => recording.audioPath;

  @override
  String get speakerId => recording.speaker;

  @override
  String? parentKey(String code) => code == 'recording_unknown' ? recordingKey(recording.id) : null;
}

/// A speaker's spoken consent, which never changes once recorded.
class ConsentAudioUpload extends UploadItem {
  const ConsentAudioUpload(this.speaker);

  final Speaker speaker;

  @override
  String get key => '${speakerKey(speaker.id)}/consent-audio';

  @override
  String get digest => speaker.consentAudioPath!;

  @override
  String get speakerId => speaker.id;

  @override
  String? parentKey(String code) => code == 'speaker_unknown' ? speakerKey(speaker.id) : null;
}

class ValidationUpload extends UploadItem {
  const ValidationUpload(this.validation);

  final Validation validation;

  @override
  String get key => 'validations/${validation.recording}/${validation.validator}';

  @override
  String get digest => _rowDigest(validation.toJson());

  /// The validator, as the recording's own speaker answers `recording_unknown` once withdrawn.
  @override
  String get speakerId => validation.validator;

  @override
  String? parentKey(String code) => switch (code) {
    'recording_unknown' => recordingKey(validation.recording),
    'speaker_unknown' => speakerKey(validation.validator),
    _ => null,
  };
}

String speakerKey(String speakerId) => 'speakers/$speakerId';

String recordingKey(String recordingId) => 'recordings/$recordingId';

/// Everything the collection holds for the server, in the order the device
/// API asks for: withdrawals, speakers, recordings, recording audio, spoken
/// consent, then checks.
///
/// Holds only what [mayUpload] lets go, and the withdrawals of [sentSpeakers]:
/// the server never had the others.
List<UploadItem> uploadItems({
  required List<Speaker> speakers,
  required List<Recording> recordings,
  required List<Validation> validations,
  required Set<String> sentSpeakers,
}) {
  final uploading = {
    for (final speaker in speakers)
      if (mayUpload(speaker)) speaker.id,
  };
  final speakerOf = {for (final recording in recordings) recording.id: recording.speaker};
  return [
    for (final speaker in speakers)
      if (speaker.withdrawn && sentSpeakers.contains(speaker.id)) SpeakerUpload(speaker),
    for (final speaker in speakers)
      if (uploading.contains(speaker.id)) SpeakerUpload(speaker),
    for (final recording in recordings)
      if (uploading.contains(recording.speaker)) RecordingUpload(recording),
    for (final recording in recordings)
      if (uploading.contains(recording.speaker)) RecordingAudioUpload(recording),
    for (final speaker in speakers)
      if (uploading.contains(speaker.id) && speaker.hasConsentAudio) ConsentAudioUpload(speaker),
    for (final validation in validations)
      if (uploading.contains(validation.validator) && uploading.contains(speakerOf[validation.recording]))
        ValidationUpload(validation),
  ];
}

String _rowDigest(Map<String, dynamic> row) => sha256.convert(utf8.encode(jsonEncode(row))).toString();
