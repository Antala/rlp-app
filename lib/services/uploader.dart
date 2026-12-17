import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/backend_link.dart';
import '../data/collection_store.dart';
import '../data/serial_queue.dart';
import '../data/sync_ledger.dart';
import '../domain/upload_item.dart';
import 'sync_client.dart';

typedef Connect = SyncClient Function(DeviceCredentials credentials);
typedef Schedule = Timer Function(Duration delay, void Function() callback);

/// Sends whatever the server does not yet hold, one item at a time, while the
/// phone is joined.
class Uploader {
  Uploader({
    required this.store,
    required this.ledger,
    required this.link,
    required this.withdraw,
    this._connect = SyncClient.new,
    this._schedule = Timer.new,
    Random? random,
  }) : _random = random ?? Random();

  final CollectionStore store;
  final SyncLedger ledger;
  final BackendLink link;

  /// Withdraws a speaker on the phone, as the server says they have withdrawn.
  final Future<void> Function(String speakerId) withdraw;

  final Connect _connect;
  final Schedule _schedule;
  final Random _random;

  /// Whether a pass is sending.
  final sending = ValueNotifier(false);

  final _passes = SerialQueue();
  Future<void>? _queued;
  Timer? _wait;
  var _failures = 0;
  var _stopped = false;
  SyncClient? _client;

  /// Uploads now, then whenever the collection changes or the phone joins.
  void start() {
    store.revision.addListener(_onChange);
    link.status.addListener(_onLinkChange);
    uploadSoon();
  }

  /// Stops for good: nothing more is sent.
  void stop() {
    _stopped = true;
    store.revision.removeListener(_onChange);
    link.status.removeListener(_onLinkChange);
    _wait?.cancel();
    _client?.close();
  }

  /// Stops as [stop] does, and completes once a pass under way has finished
  /// writing to the collection and the ledger.
  Future<void> close() {
    stop();
    return _passes.run(() async {});
  }

  /// Sends everything pending now, without waiting out a failure, and
  /// completes once the server holds it all or refuses to go on, or once a
  /// pass already under way fails and sets a wait.
  Future<void> upload() {
    _wait?.cancel();
    _wait = null;
    return _queued ??= _passes.run(() async {
      _queued = null;
      // A pass that failed while this one was queued has set a wait, so leave the retry to it.
      if (_wait != null) return;
      return _pass();
    });
  }

  void _onChange() {
    if (_wait != null) return;
    uploadSoon();
  }

  void _onLinkChange() {
    if (link.status.value == LinkStatus.joined) return uploadSoon();
    _wait?.cancel();
    _wait = null;
  }

  /// Uploads in the background, trying again later after an error on the phone.
  void uploadSoon() =>
      unawaited(upload().catchError((Object _) => _retryLater(null), test: (error) => error is Exception));

  Future<void> _pass() async {
    final credentials = link.credentials;
    if (_stopped || credentials == null) return;
    if (ledger.server != credentials.server) await ledger.startOver(credentials.server);
    await ledger.prune(store);

    final client = _client = _connect(credentials);
    sending.value = true;
    try {
      if (!await _checkDevice(client)) return;
      await _sendPending(client, credentials);
    } finally {
      client.close();
      _client = null;
      sending.value = false;
    }
  }

  /// Makes pending again whatever the server may have lost to a restore since
  /// the last pass, and returns whether to go on sending.
  Future<bool> _checkDevice(SyncClient client) async {
    final (:outcome, :restoreNumber) = await client.checkDevice();
    if (outcome case RetryLater(:final after)) {
      _retryLater(after);
      return false;
    }
    if (outcome is Unauthorised) {
      await link.markRevoked();
      return false;
    }
    if (outcome is Done && restoreNumber != null) await ledger.observeRestoreNumber(restoreNumber);
    return !_stopped;
  }

  Future<void> _sendPending(SyncClient client, DeviceCredentials credentials) async {
    final parentsSent = <String>{};
    final withdrawnAs = <({String key, String digest})>{};
    while (!_stopped && link.credentials == credentials) {
      final item = pendingUploads(store, ledger).firstOrNull;
      if (item == null) {
        _failures = 0;
        return;
      }
      // A withdrawal on the phone that left the item as it was would only meet 410 again.
      if (withdrawnAs.contains((key: item.key, digest: item.digest))) return _retryLater(null);
      if (item is SpeakerUpload) await ledger.willSend(item.speakerId);
      if (_stopped) return;
      switch (await _send(client, item)) {
        case Done():
          _failures = 0;
          await ledger.acknowledge(item);
        case NeedsParent(:final code):
          final parent = item.parentKey(code);
          final parentRefusal = parent == null ? null : ledger.refusal(parent);
          if (parentRefusal != null) {
            await ledger.refuse(item, parentRefusal);
          } else if (parent == null || !parentsSent.add(item.key)) {
            return _retryLater(null);
          } else {
            await ledger.forget(parent);
          }
        case Withdrawn():
          withdrawnAs.add((key: item.key, digest: item.digest));
          await withdraw(item.speakerId);
        case Failed(:final code):
          await ledger.refuse(item, code);
        case RetryLater(:final after):
          return _retryLater(after);
        case Unauthorised():
          return link.markRevoked();
      }
    }
  }

  Future<SyncOutcome> _send(SyncClient client, UploadItem item) => switch (item) {
    SpeakerUpload(:final speaker) => client.putSpeaker(speaker),
    RecordingUpload(:final recording) => client.putRecording(recording),
    RecordingAudioUpload(:final recording) => client.putRecordingAudio(recording.id, store.audioFile(recording.id)),
    ConsentAudioUpload(:final speaker) => client.putConsentAudio(speaker.id, store.consentAudioFile(speaker.id)),
    ValidationUpload(:final validation) => client.putValidation(validation),
  };

  /// Waits [after], when the server asked for it, or longer after each failure in a row.
  void _retryLater(Duration? after) {
    if (_stopped) return;
    final backoff = backoffDelay(_failures++, _random);
    _wait?.cancel();
    _wait = _schedule(after != null && after > backoff ? after : backoff, uploadSoon);
  }
}

/// 5 s doubling to 15 min after each failure, give or take a fifth so that
/// phones do not retry in step.
Duration backoffDelay(int failures, Random random) {
  final seconds = min(5 * pow(2, min(failures, 8)), 900);
  final jitter = 0.8 + 0.4 * random.nextDouble();
  return Duration(milliseconds: (seconds * 1000 * jitter).round());
}
