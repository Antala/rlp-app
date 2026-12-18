import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/backend_link.dart';
import 'package:rlp_app/data/collection_store.dart';
import 'package:rlp_app/data/speaker_picture_store.dart';
import 'package:rlp_app/data/sync_ledger.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/join_code.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/speaker.dart';
import 'package:rlp_app/domain/speaker_picture.dart';
import 'package:rlp_app/domain/upload_item.dart';
import 'package:rlp_app/domain/validation.dart';
import 'package:rlp_app/services/sync_client.dart';
import 'package:rlp_app/services/uploader.dart';

import '../support/fake_backend.dart';
import '../support/fakes.dart';
import '../support/wav_fixture.dart';

final today = CalendarDate(2026, 12, 14);

Speaker speaker(String id, {bool consentAudio = false, Set<ConsentScope> scopes = const {ConsentScope.training}}) =>
    Speaker(id: id, variety: 'kyu', scopes: scopes, hasConsentAudio: consentAudio, consentedOn: today);

Recording recording(String id, String speakerId) => Recording(
  id: id,
  language: 'kyu',
  script: 'Kali',
  text: 'made-up words',
  textStatus: TextStatus.transcribed,
  english: 'Where is the bus stop?',
  mode: RecordingMode.phrase,
  promptId: 'bus-stop',
  speaker: speakerId,
  durationSeconds: 1,
  recordedOn: today,
  appVersion: '1.0.0',
);

Validation check(String recording, String validator, {String? correctedText}) =>
    Validation(recording: recording, validator: validator, verdict: Verdict.ok, correctedText: correctedText);

const alice = 'spk-0a1b2c';
const bryn = 'spk-3d4e5f';
const cara = 'spk-6a7b8c';
const clip = '4f1c2b7e-0d3a-4c5e-9f6a-1b2c3d4e5f60';
const second = '9e8d7c6b-5a4f-4e3d-8c2b-1a0f9e8d7c6b';
const code = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';

/// A timer that only fires when the test says so.
class HeldTimer implements Timer {
  HeldTimer(this.delay, this._callback);

  final Duration delay;
  final void Function() _callback;
  var _active = true;

  void fire() {
    _active = false;
    _callback();
  }

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;
}

/// A client whose recording upload never answers, as if the app were killed while sending it.
class StallingClient extends SyncClient {
  StallingClient(super.credentials);

  @override
  Future<SyncOutcome> putRecording(Recording recording) => Completer<SyncOutcome>().future;
}

/// A client whose speaker upload never answers, as if the app were killed while sending it.
class StallingSpeakerClient extends SyncClient {
  StallingSpeakerClient(super.credentials, this.reached);

  /// Completes once a speaker is being sent.
  final Completer<void> reached;

  @override
  Future<SyncOutcome> putSpeaker(Speaker speaker) {
    reached.complete();
    return Completer<SyncOutcome>().future;
  }
}

/// A client that calls [starting] as a recording's audio upload begins, then sends it.
class StoppingAudioClient extends SyncClient {
  StoppingAudioClient(super.credentials, this.starting);

  final void Function() starting;

  @override
  Future<SyncOutcome> putRecordingAudio(String recordingId, File audio) {
    starting();
    return super.putRecordingAudio(recordingId, audio);
  }
}

/// A client that awaits [sending] as a speaker upload begins, then sends it.
class ChangingClient extends SyncClient {
  ChangingClient(super.credentials, this.sending);

  final Future<void> Function() sending;

  @override
  Future<SyncOutcome> putSpeaker(Speaker speaker) async {
    await sending();
    return super.putSpeaker(speaker);
  }
}

/// A client to whose device check the server answers with a new restore number each time.
class ShiftingClient extends SyncClient {
  ShiftingClient(super.credentials);

  static var _checks = 0;

  @override
  Future<({SyncOutcome outcome, String? restoreNumber})> checkDevice() async =>
      (outcome: const Done(), restoreNumber: '${_checks++}'.padLeft(32, '0'));
}

void main() {
  late Directory root;
  late FakeBackend backend;
  late CollectionStore store;
  late SyncLedger ledger;
  late BackendLink link;
  late List<HeldTimer> timers;
  late Uploader uploader;

  Uploader uploaderFor(
    CollectionStore store,
    SyncLedger ledger, {
    Connect connect = SyncClient.new,
    Future<void> Function(String speakerId)? withdraw,
  }) => Uploader(
    store: store,
    ledger: ledger,
    link: link,
    withdraw: withdraw ?? store.withdraw,
    connect: connect,
    schedule: (delay, callback) {
      final timer = HeldTimer(delay, callback);
      timers.add(timer);
      return timer;
    },
    random: Random(1),
  );

  setUp(() async {
    root = await Directory.systemTemp.createTemp('uploader');
    backend = await FakeBackend.start();
    backend.codes.add(code);
    store = await CollectionStore.open(Directory('${root.path}/collection'));
    ledger = await SyncLedger.open(File('${root.path}/collection/sync.json'));
    link = await BackendLink.open(MemorySecretStore(), packId: 'karenni');
    await link.join(JoinCode(server: backend.url, code: code));
    backend.requests.clear();
    timers = [];
    uploader = uploaderFor(store, ledger);
  });

  tearDown(() async {
    uploader.stop();
    await backend.stop();
    await root.delete(recursive: true);
  });

  Future<File> wav(String name) => File('${root.path}/$name.wav').writeAsBytes(silentWav());

  /// The uploads asked for, leaving out each pass's device check.
  List<String> sent() => [
    for (final request in backend.requests)
      if (!(request.method == 'GET' && request.path == '/v1/device')) request.path.replaceFirst('/v1/', ''),
  ];

  Future<void> until(bool Function() condition) async {
    for (var i = 0; i < 200 && !condition(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(condition(), isTrue);
  }

  test('sends no speaker\'s picture', () async {
    await store.registerSpeaker(speaker(alice));
    await store.addRecording(recording(clip, alice), await wav('clip'));
    final pictures = await SpeakerPictureStore.open(File('${store.root.path}/pictures.json'), speakers: {alice});
    await pictures.choose(alice, (picture: SpeakerPicture.rooster, colour: SpeakerColour.purple));

    for (final item in pendingUploads(store, ledger)) {
      final row = switch (item) {
        SpeakerUpload(:final speaker) => speaker.toJson(),
        RecordingUpload(:final recording) || RecordingAudioUpload(:final recording) => recording.toJson(),
        ValidationUpload(:final validation) => validation.toJson(),
        _ => <String, dynamic>{},
      };
      expect(jsonEncode(row), isNot(matches(RegExp('picture|colour|rooster|purple'))), reason: item.key);
    }
    await uploader.upload();

    expect(backend.requests, isNotEmpty);
    for (final request in backend.requests) {
      expect(jsonEncode(request.body), isNot(matches(RegExp('picture|colour|rooster|purple'))), reason: request.path);
    }
  });

  test('sends the collection in the order the device API asks for', () async {
    await store.registerSpeaker(speaker(cara));
    await uploader.upload();
    backend.requests.clear();
    await store.registerSpeaker(speaker(alice, consentAudio: true), consentAudio: await wav('consent'));
    await store.registerSpeaker(speaker(bryn));
    await store.addRecording(recording(clip, alice), await wav('clip'));
    await store.addValidation(check(clip, bryn));
    await store.withdraw(cara);

    await uploader.upload();

    expect(sent(), [
      'speakers/$cara',
      'speakers/$alice',
      'speakers/$bryn',
      'recordings/$clip',
      'recordings/$clip/audio',
      'speakers/$alice/consent-audio',
      'validations/$clip/$bryn',
    ]);
    expect(pendingUploads(store, ledger), isEmpty);
    expect(backend.tombstones, {cara});
  });

  test(
    'a speaker who allowed only the phrasebook, with their recordings and spoken consent, stays on the phone',
    () async {
      await store.registerSpeaker(speaker(alice));
      await store.registerSpeaker(speaker(bryn));
      await store.registerSpeaker(
        speaker(cara, consentAudio: true, scopes: {ConsentScope.phrasebook}),
        consentAudio: await wav('consent'),
      );
      await store.addRecording(recording(clip, alice), await wav('clip'));
      await store.addRecording(recording(second, cara), await wav('second'));
      await store.addValidation(check(clip, bryn));

      await uploader.upload();

      expect(sent(), [
        'speakers/$alice',
        'speakers/$bryn',
        'recordings/$clip',
        'recordings/$clip/audio',
        'validations/$clip/$bryn',
      ]);
      expect(pendingUploads(store, ledger), isEmpty);
    },
  );

  test('withdrawing a speaker who allowed only the phrasebook sends nothing', () async {
    await store.registerSpeaker(speaker(cara, scopes: {ConsentScope.phrasebook}));
    await store.addRecording(recording(second, cara), await wav('second'));
    await uploader.upload();

    await store.withdraw(cara);
    await uploader.upload();

    expect(sent(), isEmpty);
    expect(backend.tombstones, isEmpty);
  });

  test('withdrawing a speaker whose first upload got no answer still sends the withdrawal', () async {
    await store.registerSpeaker(speaker(alice));
    final reached = Completer<void>();
    unawaited(
      uploaderFor(store, ledger, connect: (credentials) => StallingSpeakerClient(credentials, reached)).upload(),
    );
    await reached.future;

    await store.withdraw(alice);
    final reopened = await SyncLedger.open(File('${root.path}/collection/sync.json'));
    await uploaderFor(store, reopened).upload();

    expect(sent(), ['speakers/$alice']);
    expect(backend.tombstones, {alice});
  });

  test('sends nothing again once the server holds it', () async {
    await store.registerSpeaker(speaker(alice));
    await store.addRecording(recording(clip, alice), await wav('clip'));
    await uploader.upload();
    backend.requests.clear();

    await uploader.upload();
    expect(sent(), isEmpty);
  });

  test('sends a correction as a check only, leaving the recording on the server as it was', () async {
    await store.registerSpeaker(speaker(alice));
    await store.registerSpeaker(speaker(bryn));
    await store.addRecording(recording(clip, alice), await wav('clip'));
    await uploader.upload();
    backend.requests.clear();

    await store.addValidation(check(clip, bryn, correctedText: 'other made-up words'));
    await uploader.upload();

    expect(sent(), ['validations/$clip/$bryn']);
    expect(backend.recordings[clip]!['text'], recording(clip, alice).text);
  });

  test('sends nothing unless joined', () async {
    await link.leave();
    backend.requests.clear();
    await store.registerSpeaker(speaker(alice));

    await uploader.upload();
    expect(sent(), isEmpty);
  });

  test('sends a speaker the server has lost before their recording', () async {
    await store.registerSpeaker(speaker(alice));
    await uploader.upload();
    backend.speakers.clear();
    backend.requests.clear();

    await store.addRecording(recording(clip, alice), await wav('clip'));
    await uploader.upload();

    expect(sent(), ['recordings/$clip', 'speakers/$alice', 'recordings/$clip', 'recordings/$clip/audio']);
    expect(pendingUploads(store, ledger), isEmpty);
  });

  test('a speaker withdrawn on the server is withdrawn on the phone', () async {
    backend.tombstones.add(alice);
    await store.registerSpeaker(speaker(alice));
    await store.addRecording(recording(clip, alice), await wav('clip'));

    await uploader.upload();

    expect(store.speaker(alice)!.withdrawn, isTrue);
    expect(store.recordings, isEmpty);
    expect(sent(), ['speakers/$alice', 'speakers/$alice']);
    expect(pendingUploads(store, ledger), isEmpty);
  });

  test('a withdrawal on the phone that leaves the item as it was waits instead of sending it again', () async {
    backend.tombstones.add(alice);
    await store.registerSpeaker(speaker(alice));
    final withdrawals = <String>[];
    uploader = uploaderFor(
      store,
      ledger,
      withdraw: (speakerId) async {
        withdrawals.add(speakerId);
        if (withdrawals.length == 3) uploader.stop();
      },
    );

    await uploader.upload();

    expect(sent(), ['speakers/$alice']);
    expect(withdrawals, [alice]);
    expect(timers, hasLength(1));
  });

  test('a check refused as withdrawn withdraws its validator, not the speaker checked', () async {
    await store.registerSpeaker(speaker(alice));
    await store.registerSpeaker(speaker(bryn));
    await store.addRecording(recording(clip, alice), await wav('clip'));
    await uploader.upload();
    backend.tombstones.add(bryn);

    await store.addValidation(check(clip, bryn));
    await uploader.upload();

    expect(store.speaker(bryn)!.withdrawn, isTrue);
    expect(store.speaker(alice)!.withdrawn, isFalse);
    expect(store.recordings, hasLength(1));
  });

  test('a speaker another phone owns is refused, with everything of theirs, and never sent again', () async {
    final other = SyncClient((server: backend.url, token: backend.issueToken()));
    addTearDown(other.close);
    await other.putSpeaker(speaker(alice));
    backend.requests.clear();
    await store.registerSpeaker(speaker(alice));
    await store.addRecording(recording(clip, alice), await wav('clip'));

    await uploader.upload();
    final items = uploadItems(
      speakers: store.speakers,
      recordings: store.recordings,
      validations: [],
      sentSpeakers: ledger.sentSpeakers,
    );
    expect(
      [for (final item in items) ledger.refusalOf(item)],
      ['owned_elsewhere', 'owned_elsewhere', 'owned_elsewhere'],
    );
    expect(timers, isEmpty);

    backend.requests.clear();
    await uploader.upload();
    expect(sent(), isEmpty);
  });

  test('a revoked token stops uploading and says the phone is revoked', () async {
    backend.tokens.clear();
    await store.registerSpeaker(speaker(alice));
    await store.registerSpeaker(speaker(bryn));

    await uploader.upload();

    expect(sent(), isEmpty);
    expect(link.status.value, LinkStatus.revoked);
    expect(timers, isEmpty);
  });

  test('a token revoked during a pass stops uploading and says the phone is revoked', () async {
    await store.registerSpeaker(speaker(alice));
    await store.registerSpeaker(speaker(bryn));
    backend.reply(401, method: 'PUT', body: {'error': 'unauthorised', 'message': 'Refused.'});

    await uploader.upload();

    expect(sent(), ['speakers/$alice']);
    expect(link.status.value, LinkStatus.revoked);
    expect(timers, isEmpty);
  });

  test('a pass that leaves nothing to send ends the failures in a row', () async {
    backend.reply(503, method: 'GET');
    await uploader.upload();
    timers.single.fire();
    await until(() => backend.requests.length == 2);
    await uploader.upload();

    await store.registerSpeaker(speaker(alice));
    backend.reply(503, method: 'PUT');
    await uploader.upload();

    expect(timers.last.delay.inMilliseconds, inInclusiveRange(4000, 6000));
  });

  test(
    'a phone whose token the server lost that first meets the limit on failed authentications waits, then stops at 401',
    () async {
      backend.tokens.clear();
      backend.failedAuthentications.addAll(List.filled(10, DateTime.now()));
      await store.registerSpeaker(speaker(alice));

      await uploader.upload();
      expect(link.status.value, LinkStatus.joined);
      expect(timers, hasLength(1));

      backend.failedAuthentications.clear();
      timers.single.fire();
      await until(() => link.status.value == LinkStatus.revoked);
    },
  );

  test('waits longer after each failure, at most the server\'s wait, and starts again after a success', () async {
    await store.registerSpeaker(speaker(alice));
    final waits = <Duration>[];
    for (var i = 0; i < 3; i++) {
      backend.reply(503, method: 'PUT');
      await uploader.upload();
      waits.add(timers.last.delay);
    }
    backend.reply(429, method: 'PUT', headers: {'Retry-After': '3600'});
    await uploader.upload();
    waits.add(timers.last.delay);

    expect(waits[0].inMilliseconds, inInclusiveRange(4000, 6000));
    expect(waits[1].inMilliseconds, inInclusiveRange(8000, 12000));
    expect(waits[2].inMilliseconds, inInclusiveRange(16000, 24000));
    expect(waits[3], const Duration(hours: 1));

    await uploader.upload();
    expect(pendingUploads(store, ledger), isEmpty);
    await store.registerSpeaker(speaker(bryn));
    backend.reply(503, method: 'PUT');
    await uploader.upload();
    expect(timers.last.delay.inMilliseconds, inInclusiveRange(4000, 6000));
  });

  test('never waits more than 15 minutes, give or take a fifth', () async {
    await store.registerSpeaker(speaker(alice));
    for (var i = 0; i < 12; i++) {
      backend.reply(503, method: 'PUT');
      await uploader.upload();
    }
    expect(timers.last.delay.inMilliseconds, inInclusiveRange(720000, 1080000));
  });

  test('tries again when the wait is over', () async {
    await store.registerSpeaker(speaker(alice));
    backend.reply(503, method: 'PUT');
    await uploader.upload();

    timers.single.fire();
    await until(() => backend.speakers.containsKey(alice));
  });

  test('a change to the collection starts uploading, unless waiting after a failure', () async {
    uploader.start();
    await store.registerSpeaker(speaker(alice));
    await until(() => backend.speakers.containsKey(alice));

    backend.reply(503, method: 'PUT');
    await store.registerSpeaker(speaker(bryn));
    await until(() => timers.length == 1);
    final asked = backend.requests.length;
    await store.registerSpeaker(speaker(cara));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(backend.requests, hasLength(asked));
  });

  test('a change during a failing pass waits out the backoff', () async {
    await store.registerSpeaker(speaker(alice));
    var changed = false;
    final changing = uploaderFor(
      store,
      ledger,
      connect: (credentials) => ChangingClient(credentials, () async {
        if (changed) return;
        changed = true;
        await store.registerSpeaker(speaker(bryn));
      }),
    );
    addTearDown(changing.stop);
    backend.reply(503, method: 'PUT');

    changing.start();
    await until(() => timers.isNotEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(changed, isTrue);
    expect(sent(), ['speakers/$alice']);
    expect(timers.single.delay, lessThan(const Duration(seconds: 7)));

    timers.single.fire();
    await until(() => backend.speakers.containsKey(alice) && backend.speakers.containsKey(bryn));
  });

  test('joining starts uploading what was collected before', () async {
    await link.leave();
    await store.registerSpeaker(speaker(alice));
    uploader.start();
    backend.codes.add(code);

    await link.join(JoinCode(server: backend.url, code: code));
    await until(() => backend.speakers.containsKey(alice));
  });

  test('stopping cancels the wait and ignores changes', () async {
    uploader.start();
    backend.reply(503, method: 'PUT');
    await store.registerSpeaker(speaker(alice));
    await until(() => timers.length == 1);

    uploader.stop();
    expect(timers.single.isActive, isFalse);
    final asked = backend.requests.length;
    await store.registerSpeaker(speaker(bryn));
    await uploader.upload();
    expect(backend.requests, hasLength(asked));
  });

  test('closing completes once the pass under way has finished', () async {
    final gate = Completer<void>();
    final reached = Completer<void>();
    uploader.stop();
    uploader = uploaderFor(
      store,
      ledger,
      connect: (credentials) => ChangingClient(credentials, () {
        reached.complete();
        return gate.future;
      }),
    );
    await store.registerSpeaker(speaker(alice));
    unawaited(uploader.upload());
    await reached.future;

    var closed = false;
    unawaited(uploader.close().then((_) => closed = true));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(closed, isFalse);

    gate.complete();
    await until(() => closed);
  });

  test('stopping during a pass sends nothing more', () async {
    await store.registerSpeaker(speaker(alice));
    ledger.revision.addListener(() {
      if (ledger.sentSpeakers.contains(alice)) uploader.stop();
    });

    await uploader.upload();
    expect(ledger.sentSpeakers, contains(alice));
    expect(sent(), isEmpty);
  });

  test('stopping as an audio upload begins sends nothing more', () async {
    await store.registerSpeaker(speaker(alice));
    await store.addRecording(recording(clip, alice), await wav('clip'));
    var started = false;
    late final Uploader stopping;
    stopping = uploaderFor(
      store,
      ledger,
      connect: (credentials) => StoppingAudioClient(credentials, () {
        started = true;
        stopping.stop();
      }),
    );

    await stopping.upload();
    expect(started, isTrue);
    expect(sent(), ['speakers/$alice', 'recordings/$clip']);
  });

  test('a phone killed mid-upload sends only what the server has not acknowledged', () async {
    await store.registerSpeaker(speaker(alice));
    await store.addRecording(recording(clip, alice), await wav('clip'));
    unawaited(uploaderFor(store, ledger, connect: StallingClient.new).upload());
    await until(
      () =>
          backend.speakers.containsKey(alice) && ledger.stateOf(SpeakerUpload(speaker(alice))) == UploadState.uploaded,
    );
    backend.requests.clear();

    // Wait for the saved ledger a restarted phone would read, not the one in memory.
    final saved = File('${root.path}/collection/sync.json');
    var reopenedLedger = await SyncLedger.open(saved);
    for (var i = 0; i < 200 && reopenedLedger.stateOf(SpeakerUpload(speaker(alice))) != UploadState.uploaded; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      reopenedLedger = await SyncLedger.open(saved);
    }
    expect(reopenedLedger.stateOf(SpeakerUpload(speaker(alice))), UploadState.uploaded);
    final reopened = await CollectionStore.open(Directory('${root.path}/collection'));
    await uploaderFor(reopened, reopenedLedger).upload();

    expect(sent(), ['recordings/$clip', 'recordings/$clip/audio']);
  });

  test('joining another server sends everything again', () async {
    await store.registerSpeaker(speaker(alice));
    await uploader.upload();
    final other = await FakeBackend.start();
    addTearDown(other.stop);
    other.codes.add(code);
    await link.leave();

    await link.join(JoinCode(server: other.url, code: code));
    await uploader.upload();
    expect(other.speakers.keys, [alice]);
  });
  group('after the server is restored', () {
    Future<void> collect() async {
      await store.registerSpeaker(speaker(alice, consentAudio: true), consentAudio: await wav('consent'));
      await store.registerSpeaker(speaker(bryn));
      await store.addRecording(recording(clip, alice), await wav('clip'));
      await store.addValidation(check(clip, bryn));
    }

    const everything = [
      'speakers/$alice',
      'speakers/$bryn',
      'recordings/$clip',
      'recordings/$clip/audio',
      'speakers/$alice/consent-audio',
      'validations/$clip/$bryn',
    ];

    test('each pass asks for the restore number before sending, even with nothing to send', () async {
      await store.registerSpeaker(speaker(alice));
      await uploader.upload();
      await uploader.upload();

      expect(
        [for (final request in backend.requests) '${request.method} ${request.path}'],
        ['GET /v1/device', 'PUT /v1/speakers/$alice', 'GET /v1/device'],
      );
    });

    test('everything is sent again', () async {
      await collect();
      await uploader.upload();
      backend.restore();
      backend.requests.clear();

      await uploader.upload();

      expect(sent(), everything);
      expect(backend.speakers.keys, [alice, bryn]);
      expect(backend.recordingAudio.keys, [clip]);
      expect(backend.consentAudio.keys, [alice]);
      expect(backend.validations, hasLength(1));
      expect(ledger.restoreNumber, backend.restoreNumber);
    });

    test('a first restore number is kept and sends nothing again', () async {
      await collect();
      final number = backend.restoreNumber;
      backend.restoreNumber = null;
      await uploader.upload();
      backend.restoreNumber = number;
      backend.requests.clear();

      await uploader.upload();

      expect(sent(), isEmpty);
      expect(ledger.restoreNumber, number);
    });

    test('a server that gives no restore number sends nothing again', () async {
      await collect();
      await uploader.upload();
      final number = ledger.restoreNumber;
      backend.restore();
      backend.restoreNumber = null;
      backend.requests.clear();

      await uploader.upload();

      expect(sent(), isEmpty);
      expect(ledger.restoreNumber, number);
    });

    test('a withdrawn speaker\'s withdrawal is sent again, and nothing else of theirs', () async {
      await collect();
      await uploader.upload();
      await store.withdraw(alice);
      await uploader.upload();
      backend.restore();
      backend.requests.clear();

      await uploader.upload();

      expect(sent(), ['speakers/$alice', 'speakers/$bryn']);
      expect(backend.requests[1].body, containsPair('withdrawn', true));
      expect(backend.tombstones, {alice});
      expect(backend.speakers.keys, [bryn]);
      expect(backend.recordings, isEmpty);
    });

    test('a speaker who allowed only the phrasebook still stays on the phone', () async {
      await store.registerSpeaker(speaker(alice));
      await store.registerSpeaker(
        speaker(cara, consentAudio: true, scopes: {ConsentScope.phrasebook}),
        consentAudio: await wav('consent'),
      );
      await store.addRecording(recording(second, cara), await wav('second'));
      await uploader.upload();
      backend.restore();
      backend.requests.clear();

      await uploader.upload();

      expect(sent(), ['speakers/$alice']);
    });

    test('rejoining sends everything again', () async {
      await collect();
      await uploader.upload();
      backend.restore();
      backend.revokeAll();
      await uploader.upload();
      expect(link.status.value, LinkStatus.revoked);
      backend.codes.add(code);
      await link.join(JoinCode(server: backend.url, code: code));
      backend.requests.clear();

      await uploader.upload();

      expect(sent(), everything);
    });

    test('a server whose restore number changes on every answer has each pass send each item once', () async {
      await store.registerSpeaker(speaker(alice));
      await store.addRecording(recording(clip, alice), await wav('clip'));
      final shifting = uploaderFor(store, ledger, connect: ShiftingClient.new);
      addTearDown(shifting.stop);

      for (var pass = 0; pass < 3; pass++) {
        backend.requests.clear();
        await shifting.upload();
        expect(sent(), ['speakers/$alice', 'recordings/$clip', 'recordings/$clip/audio'], reason: 'pass $pass');
      }
    });

    test('a failed check waits out the backoff, or the server\'s wait, and sends nothing', () async {
      await store.registerSpeaker(speaker(alice));
      backend.reply(503);
      await uploader.upload();
      expect(timers.last.delay.inMilliseconds, inInclusiveRange(4000, 6000));

      backend.reply(429, body: {'error': 'rate_limited', 'message': 'Refused.'}, headers: {'retry-after': '3600'});
      await uploader.upload();
      expect(timers.last.delay, const Duration(hours: 1));

      expect(sent(), isEmpty);
      expect(ledger.restoreNumber, isNull);
    });

    test('a check answered outside the device API sends anyway, keeping no restore number', () async {
      await store.registerSpeaker(speaker(alice));
      backend.reply(
        404,
        body: {'error': 'not_found', 'message': 'Refused.'},
        headers: {'rlp-restore-number': '0' * 32},
      );

      await uploader.upload();

      expect(sent(), ['speakers/$alice']);
      expect(ledger.restoreNumber, isNull);
    });
  });
}
