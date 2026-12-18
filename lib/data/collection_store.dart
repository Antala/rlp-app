import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../domain/consent_policy.dart';
import '../domain/recording.dart';
import '../domain/speaker.dart';
import '../domain/text_status_rules.dart';
import '../domain/validation.dart';
import 'serial_queue.dart';

class ConsentException implements Exception {
  ConsentException(this.message);

  final String message;

  @override
  String toString() => 'ConsentException: $message';
}

/// The collection on this device, kept as the same JSONL files and WAV
/// folders as an export so it can be inspected directly.
class CollectionStore {
  CollectionStore._(this.root, this._speakers, this._recordings, this._validations);

  /// Opens the collection in [root], creating its folders if needed.
  ///
  /// Finishes any withdrawal that was interrupted and deletes every file the
  /// lists do not account for, so no audio outlives its speaker's consent.
  static Future<CollectionStore> open(Directory root) async {
    await Directory('${root.path}/audio').create(recursive: true);
    await Directory('${root.path}/consent').create(recursive: true);
    final store = CollectionStore._(
      root,
      await _readLines(File('${root.path}/$speakersFileName'), Speaker.fromJson),
      await _readLines(File('${root.path}/$manifestFileName'), Recording.fromJson),
      await _readLines(File('${root.path}/$validationsFileName'), Validation.fromJson),
    );
    await store._dropWithdrawnContributions();
    await store._deleteUnlistedFiles();
    return store;
  }

  static const manifestFileName = 'manifest.jsonl';
  static const speakersFileName = 'speakers.jsonl';
  static const validationsFileName = 'validations.jsonl';

  final Directory root;
  final List<Speaker> _speakers;
  final List<Recording> _recordings;
  final List<Validation> _validations;
  final _writes = SerialQueue();

  /// Counts the changes made since opening.
  final revision = ValueNotifier(0);

  List<Speaker> get speakers => List.unmodifiable(_speakers);
  List<Recording> get recordings => List.unmodifiable(_recordings);
  List<Validation> get validations => List.unmodifiable(_validations);

  /// The recordings with their checks applied, for showing and checking;
  /// [recordings] holds each as its speaker saved it.
  List<Recording> get checkedRecordings => applyChecks(_recordings, _validations, speakersById);

  Map<String, Speaker> get speakersById => {for (final speaker in _speakers) speaker.id: speaker};

  Speaker? speaker(String id) => speakersById[id];

  File audioFile(String recordingId) => File('${root.path}/audio/$recordingId.wav');

  File consentAudioFile(String speakerId) => File('${root.path}/consent/$speakerId.wav');

  /// Adds [speaker], moving [consentAudio] into the collection when given.
  ///
  /// Throws [ConsentException] unless the speaker agreed to at least one use.
  Future<void> registerSpeaker(Speaker speaker, {File? consentAudio}) =>
      _change(() => _registerSpeaker(speaker, consentAudio));

  Future<void> _registerSpeaker(Speaker speaker, File? consentAudio) async {
    if (!mayRegister(speaker.scopes)) {
      throw ConsentException('${speaker.id} has not agreed to any use of their recordings');
    }
    if (speakersById.containsKey(speaker.id)) {
      throw StateError('Speaker ${speaker.id} is already registered');
    }
    if (speaker.hasConsentAudio != (consentAudio != null)) {
      throw ArgumentError('Consent audio must be given exactly when the speaker has some');
    }
    if (consentAudio != null) {
      await _move(consentAudio, consentAudioFile(speaker.id));
    }
    try {
      await _saveSpeakers([..._speakers, speaker]);
    } catch (_) {
      if (consentAudio != null) {
        await _move(consentAudioFile(speaker.id), consentAudio);
      }
      rethrow;
    }
    _speakers.add(speaker);
  }

  /// Adds [recording], moving [audio] into the collection.
  ///
  /// Throws [ConsentException] unless the speaker is registered and has not withdrawn.
  Future<void> addRecording(Recording recording, File audio) => _change(() => _addRecording(recording, audio));

  Future<void> _addRecording(Recording recording, File audio) async {
    if (!mayRecord(speaker(recording.speaker))) {
      throw ConsentException('${recording.speaker} has not consented to be recorded');
    }
    await _move(audio, audioFile(recording.id));
    try {
      await _saveRecordings([..._recordings, recording]);
    } catch (_) {
      await _move(audioFile(recording.id), audio);
      rethrow;
    }
    _recordings.add(recording);
  }

  /// Recordings that [validatorId] may still check, with their checks
  /// applied: none unless they may check others, and then not their own, not
  /// yet checked by them, and from speakers who allowed training.
  List<Recording> recordingsToValidate(String validatorId) {
    final speakers = speakersById;
    if (!mayCheck(speakers[validatorId])) return const [];

    final checked = {
      for (final validation in _validations)
        if (validation.validator == validatorId) validation.recording,
    };
    return [
      for (final recording in checkedRecordings)
        if (recording.speaker != validatorId &&
            !checked.contains(recording.id) &&
            mayValidate(speakers[recording.speaker]))
          recording,
    ];
  }

  /// Records [validation], leaving its recording as its speaker saved it.
  ///
  /// Throws [ConsentException] unless its checker may check others and the
  /// speaker checked allowed it.
  Future<void> addValidation(Validation validation) => _change(() => _addValidation(validation));

  Future<void> _addValidation(Validation validation) async {
    if (!mayCheck(speaker(validation.validator))) {
      throw ConsentException('${validation.validator} may not check others\' recordings');
    }
    final index = _recordings.indexWhere((recording) => recording.id == validation.recording);
    if (index < 0) {
      throw ArgumentError('No recording ${validation.recording}');
    }
    if (_recordings[index].speaker == validation.validator) {
      throw ArgumentError('A speaker may not validate their own recording');
    }
    if (!mayValidate(speaker(_recordings[index].speaker))) {
      throw ConsentException('${_recordings[index].speaker} did not allow their recordings to be checked');
    }
    await _saveValidations([..._validations, validation]);
    _validations.add(validation);
  }

  /// Withdraws [speakerId]: marks them withdrawn, then deletes their
  /// recordings, consent audio and every validation they touched.
  Future<void> withdraw(String speakerId) => _change(() => _withdraw(speakerId));

  Future<void> _withdraw(String speakerId) async {
    final index = _speakers.indexWhere((speaker) => speaker.id == speakerId);
    if (index < 0) {
      throw ArgumentError('No speaker $speakerId');
    }
    // Persist the withdrawal first, so an interrupted deletion still leaves
    // the speaker excluded from playback and export.
    final withdrawn = _speakers[index].withdraw();
    await _saveSpeakers([..._speakers]..[index] = withdrawn);
    _speakers[index] = withdrawn;

    final removed = await _dropWithdrawnContributions();
    for (final id in removed) {
      await _deleteIfPresent(audioFile(id));
    }
    await _deleteIfPresent(consentAudioFile(speakerId));
  }

  /// Drops recordings whose speaker is withdrawn or unknown, every
  /// validation touching them or made by such a speaker, and every ok given
  /// to a correction that speaker made. Returns the ids of the dropped
  /// recordings.
  Future<Set<String>> _dropWithdrawnContributions() async {
    final current = {
      for (final speaker in _speakers)
        if (!speaker.withdrawn) speaker.id,
    };
    final removed = {
      for (final recording in _recordings)
        if (!current.contains(recording.speaker)) recording.id,
    };
    final validationCount = _validations.length;
    final dropped = _oksOfDroppedCorrections(current);
    _recordings.removeWhere((recording) => removed.contains(recording.id));
    _validations.removeWhere(
      (validation) =>
          !current.contains(validation.validator) ||
          removed.contains(validation.recording) ||
          dropped.contains(validation),
    );
    if (removed.isEmpty && _validations.length == validationCount) {
      return removed;
    }
    await _saveRecordings(_recordings);
    await _saveValidations(_validations);
    return removed;
  }

  /// The oks that confirm a correction by a checker not in [current]: each ok
  /// after such a correction, up to the next correction by a current checker.
  Set<Validation> _oksOfDroppedCorrections(Set<String> current) {
    final confirming = <String>{};
    final oks = <Validation>{};
    for (final validation in _validations) {
      final correction = validation.correctedText?.trim().isNotEmpty ?? false;
      if (correction) {
        if (current.contains(validation.validator)) {
          confirming.remove(validation.recording);
        } else {
          confirming.add(validation.recording);
        }
      } else if (validation.verdict == Verdict.ok && confirming.contains(validation.recording)) {
        oks.add(validation);
      }
    }
    return oks;
  }

  /// Deletes audio and consent audio the lists do not refer to, and list
  /// files left half-written.
  Future<void> _deleteUnlistedFiles() async {
    final audio = {for (final recording in _recordings) audioFile(recording.id).path};
    final consent = {
      for (final speaker in _speakers)
        if (!speaker.withdrawn && speaker.hasConsentAudio) consentAudioFile(speaker.id).path,
    };
    await _deleteFilesExcept(Directory('${root.path}/audio'), audio);
    await _deleteFilesExcept(Directory('${root.path}/consent'), consent);
    await for (final entry in root.list()) {
      if (entry is File && entry.path.endsWith('.tmp')) {
        await entry.delete();
      }
    }
  }

  Future<void> _change(Future<void> Function() task) => _writes.run(() async {
    await task();
    revision.value++;
  });

  Future<void> _saveSpeakers(List<Speaker> speakers) => _writeLines(File('${root.path}/$speakersFileName'), speakers);

  Future<void> _saveRecordings(List<Recording> recordings) =>
      _writeLines(File('${root.path}/$manifestFileName'), recordings);

  Future<void> _saveValidations(List<Validation> validations) =>
      _writeLines(File('${root.path}/$validationsFileName'), validations);
}

/// Encodes one JSON object per line.
String encodeJsonLines(Iterable<Object> items) => items.map((item) => '${jsonEncode(item)}\n').join();

Future<List<T>> _readLines<T>(File file, T Function(Map<String, dynamic> json) fromJson) async {
  if (!await file.exists()) {
    return [];
  }
  final lines = await file.readAsLines();
  return [
    for (final line in lines)
      if (line.trim().isNotEmpty) _parseRow(line, fromJson),
  ];
}

/// Parses one row, throwing a [FormatException] for a row of the wrong shape.
T _parseRow<T>(String line, T Function(Map<String, dynamic> json) fromJson) {
  if (jsonDecode(line) case final Map<String, dynamic> json) {
    try {
      return fromJson(json);
    } on TypeError {
      // A field missing or of the wrong type fails a cast in [fromJson].
      throw const FormatException('Not a collection row');
    } on ArgumentError {
      // A field naming no value of its enum fails in [fromJson].
      throw const FormatException('Not a collection row');
    }
  }
  throw const FormatException('Not a collection row');
}

/// Replaces [file] whole, through a temporary file, so a crash never leaves half a list.
Future<void> _writeLines(File file, Iterable<Object> items) async {
  final temporary = File('${file.path}.${const Uuid().v4()}.tmp');
  await temporary.writeAsString(encodeJsonLines(items), flush: true);
  await temporary.rename(file.path);
}

Future<void> _move(File source, File destination) async {
  try {
    await source.rename(destination.path);
  } on FileSystemException {
    // Rename fails across file systems, such as from a cache volume.
    await source.copy(destination.path);
    await source.delete();
  }
}

Future<void> _deleteIfPresent(File file) async {
  if (await file.exists()) {
    await file.delete();
  }
}

Future<void> _deleteFilesExcept(Directory directory, Set<String> keep) async {
  await for (final entry in directory.list()) {
    if (entry is File && !keep.contains(entry.path)) {
      await entry.delete();
    }
  }
}
