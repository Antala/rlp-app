import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../domain/consent_policy.dart';
import '../domain/recording.dart';
import '../domain/speaker.dart';
import '../domain/upload_item.dart';
import 'collection_store.dart';
import 'serial_queue.dart';

enum UploadState {
  waiting,
  uploaded,
  refused,

  /// Never sent, as its speaker allowed no use the server serves.
  staysOnPhone,
}

bool _holdsLedger(Map<String, dynamic> json, Map<String, dynamic> acknowledged, Map<String, dynamic> refused) =>
    json['server'] is String? &&
    json['restore_number'] is String? &&
    switch (json['sent_speakers']) {
      null => true,
      final List<dynamic> ids => ids.every((id) => id is String),
      _ => false,
    } &&
    acknowledged.values.every((digest) => digest is String) &&
    refused.values.every(
      (refusal) => refusal is Map<String, dynamic> && refusal['digest'] is String && refusal['code'] is String,
    );

/// What the server has acknowledged or refused, by item key and digest, so
/// only what changed is sent again. Holds no audio and no text.
class SyncLedger {
  SyncLedger._(this._file, this._server, this._restoreNumber, this._sentSpeakers, this._acknowledged, this._refused);

  /// Opens the ledger kept in [file], empty when there is none yet.
  ///
  /// Throws a [FormatException] when [file] holds something else.
  static Future<SyncLedger> open(File file) async {
    if (!await file.exists()) return SyncLedger._(file, null, null, {}, {}, {});
    final json = jsonDecode(await file.readAsString());
    if (json
        case {'acknowledged': final Map<String, dynamic> acknowledged, 'refused': final Map<String, dynamic> refused}
        when _holdsLedger(json as Map<String, dynamic>, acknowledged, refused)) {
      final server = json['server'] as String?;
      return SyncLedger._(
        file,
        server == null ? null : Uri.parse(server),
        json['restore_number'] as String?,
        {...(json['sent_speakers'] as List? ?? const []).cast<String>()},
        acknowledged.cast<String, String>(),
        {
          for (final MapEntry(:key, :value) in refused.entries)
            key: (digest: value['digest'] as String, code: value['code'] as String),
        },
      );
    }
    throw const FormatException('Not an upload ledger');
  }

  final File _file;
  Uri? _server;
  String? _restoreNumber;
  final Set<String> _sentSpeakers;
  final Map<String, String> _acknowledged;
  final Map<String, ({String digest, String code})> _refused;
  final _writes = SerialQueue();

  /// Counts the changes made since opening.
  final revision = ValueNotifier(0);

  /// The server the acknowledgements came from.
  Uri? get server => _server;

  /// The server's restore number last seen, or null.
  String? get restoreNumber => _restoreNumber;

  /// The speakers the server may hold, as their row was sent to it, answered or not.
  Set<String> get sentSpeakers => Set.unmodifiable(_sentSpeakers);

  UploadState stateOf(UploadItem item) {
    if (_acknowledged[item.key] == item.digest) return UploadState.uploaded;
    if (_refused[item.key]?.digest == item.digest) return UploadState.refused;
    return UploadState.waiting;
  }

  /// The server's reason for refusing [item] as it is, or null.
  String? refusalOf(UploadItem item) {
    final refusal = _refused[item.key];
    return refusal?.digest == item.digest ? refusal!.code : null;
  }

  /// Whether the server holds [recording], by [speaker], and its audio, or refused either.
  ({UploadState state, String? reason}) recordingStatus(Recording recording, Speaker? speaker) {
    if (!mayUpload(speaker)) return (state: UploadState.staysOnPhone, reason: null);
    final parts = [RecordingUpload(recording), RecordingAudioUpload(recording)];
    for (final part in parts) {
      final reason = refusalOf(part);
      if (reason != null) return (state: UploadState.refused, reason: reason);
    }
    final uploaded = parts.every((part) => stateOf(part) == UploadState.uploaded);
    return (state: uploaded ? UploadState.uploaded : UploadState.waiting, reason: null);
  }

  /// The server's reason for refusing the item with [key] as last sent, or null.
  String? refusal(String key) => _refused[key]?.code;

  /// Records that [speakerId]'s row is about to be sent, so their withdrawal
  /// is sent later even when no answer comes.
  Future<void> willSend(String speakerId) {
    if (!_sentSpeakers.add(speakerId)) return Future.value();
    return _save();
  }

  Future<void> acknowledge(UploadItem item) {
    if (item is SpeakerUpload) _sentSpeakers.add(item.speakerId);
    _refused.remove(item.key);
    _acknowledged[item.key] = item.digest;
    return _save();
  }

  Future<void> refuse(UploadItem item, String code) {
    if (item is SpeakerUpload) _sentSpeakers.add(item.speakerId);
    _acknowledged.remove(item.key);
    _refused[item.key] = (digest: item.digest, code: code);
    return _save();
  }

  /// Makes the item with [key] pending again.
  Future<void> forget(String key) {
    _acknowledged.remove(key);
    _refused.remove(key);
    return _save();
  }

  /// Forgets every item [store] no longer holds.
  Future<void> prune(CollectionStore store) {
    final held = {for (final item in _itemsOf(store, this)) item.key};
    final before = _sentSpeakers.length + _acknowledged.length + _refused.length;
    _sentSpeakers.removeWhere((speakerId) => !held.contains(speakerKey(speakerId)));
    _acknowledged.removeWhere((key, _) => !held.contains(key));
    _refused.removeWhere((key, _) => !held.contains(key));
    if (_sentSpeakers.length + _acknowledged.length + _refused.length == before) return Future.value();
    return _save();
  }

  /// Forgets everything acknowledged or refused when [number] differs from
  /// the one kept, as the server may since have been restored from a backup.
  Future<void> observeRestoreNumber(String number) {
    if (number == _restoreNumber) return Future.value();
    if (_restoreNumber != null) {
      _acknowledged.clear();
      _refused.clear();
    }
    _restoreNumber = number;
    return _save();
  }

  /// Forgets everything acknowledged or refused, as [server] holds none of it.
  Future<void> startOver(Uri server) {
    _server = server;
    _restoreNumber = null;
    _sentSpeakers.clear();
    _acknowledged.clear();
    _refused.clear();
    return _save();
  }

  /// Replaces the file whole, through a temporary file, so a crash never leaves half a ledger.
  Future<void> _save() {
    revision.value++;
    final contents = jsonEncode({
      'server': _server?.toString(),
      'restore_number': _restoreNumber,
      'sent_speakers': [..._sentSpeakers],
      'acknowledged': _acknowledged,
      'refused': {
        for (final MapEntry(:key, :value) in _refused.entries) key: {'digest': value.digest, 'code': value.code},
      },
    });
    return _writes.run(() async {
      final temporary = File('${_file.path}.${const Uuid().v4()}.tmp');
      await temporary.writeAsString(contents, flush: true);
      await temporary.rename(_file.path);
    });
  }
}

/// What [store] holds that [ledger] has neither acknowledged nor refused as it
/// is, in the order to send it.
List<UploadItem> pendingUploads(CollectionStore store, SyncLedger ledger) => [
  for (final item in _itemsOf(store, ledger))
    if (ledger.stateOf(item) == UploadState.waiting) item,
];

List<UploadItem> _itemsOf(CollectionStore store, SyncLedger ledger) => uploadItems(
  speakers: store.speakers,
  recordings: store.recordings,
  validations: store.validations,
  sentSpeakers: ledger._sentSpeakers,
);
