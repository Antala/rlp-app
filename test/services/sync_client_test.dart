import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/speaker.dart';
import 'package:rlp_app/domain/validation.dart';
import 'package:rlp_app/services/sync_client.dart';

import '../support/fake_backend.dart';
import '../support/wav_fixture.dart';

void main() {
  late Directory root;
  late FakeBackend backend;
  late SyncClient client;

  final consentedOn = CalendarDate(2026, 12, 14);

  Speaker speaker(String id, {Set<ConsentScope> scopes = const {ConsentScope.training}, bool consentAudio = false}) =>
      Speaker(id: id, variety: 'kyu', scopes: scopes, hasConsentAudio: consentAudio, consentedOn: consentedOn);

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
    recordedOn: consentedOn,
    appVersion: '1.0.0',
  );

  const alice = 'spk-0a1b2c';
  const bryn = 'spk-3d4e5f';
  const clip = '4f1c2b7e-0d3a-4c5e-9f6a-1b2c3d4e5f60';

  File wav(String name, Uint8List bytes) => File('${root.path}/$name.wav')..writeAsBytesSync(bytes);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('sync');
    backend = await FakeBackend.start();
    client = SyncClient((server: backend.url, token: backend.issueToken()));
  });

  tearDown(() async {
    client.close();
    await backend.stop();
    await root.delete(recursive: true);
  });

  group('speakers', () {
    test('a new speaker is sent as their export row', () async {
      final row = speaker(alice);
      expect(await client.putSpeaker(row), const Done());

      final request = backend.requests.single;
      expect((request.method, request.path), ('PUT', '/v1/speakers/$alice'));
      expect(request.authorisation, 'Bearer ${client.credentials.token}');
      expect(request.headers['content-type'], startsWith('application/json'));
      expect(request.body, row.toJson());
    });

    test('the same speaker again is done', () async {
      await client.putSpeaker(speaker(alice));
      expect(await client.putSpeaker(speaker(alice)), const Done());
    });

    test('a changed variety is refused for good', () async {
      await client.putSpeaker(speaker(alice));
      final changed = Speaker(
        id: alice,
        variety: 'kxf',
        scopes: const {ConsentScope.training},
        hasConsentAudio: false,
        consentedOn: consentedOn,
      );
      expect(await client.putSpeaker(changed), const Failed('immutable'));
    });

    test('a withdrawal is done and removes what the speaker gave', () async {
      await client.putSpeaker(speaker(alice));
      await client.putRecording(recording(clip, alice));

      expect(await client.putSpeaker(speaker(alice).withdraw()), const Done());
      expect(backend.recordings, isEmpty);
      expect(backend.tombstones, {alice});
    });

    test('a speaker withdrawn on the server is reported withdrawn', () async {
      await client.putSpeaker(speaker(alice).withdraw());
      expect(await client.putSpeaker(speaker(alice)), const Withdrawn());
    });

    test('a speaker another phone withdrew fails rather than withdrawing here', () async {
      final other = SyncClient((server: backend.url, token: backend.issueToken()));
      addTearDown(other.close);
      await other.putSpeaker(speaker(alice).withdraw());

      expect(await client.putSpeaker(speaker(alice)), const Failed('owned_elsewhere'));
      expect(await client.putRecording(recording(clip, alice)), const Failed('owned_elsewhere'));
    });

    test('a speaker another phone uploaded fails', () async {
      final other = SyncClient((server: backend.url, token: backend.issueToken()));
      addTearDown(other.close);
      await other.putSpeaker(speaker(alice));

      expect(await client.putSpeaker(speaker(alice)), const Failed('owned_elsewhere'));
    });
  });

  group('recordings', () {
    test('a recording before its speaker needs the speaker first', () async {
      expect(await client.putRecording(recording(clip, alice)), const NeedsParent('speaker_unknown'));
    });

    test('a recording after its speaker is sent as its export row', () async {
      await client.putSpeaker(speaker(alice));
      final row = recording(clip, alice);

      expect(await client.putRecording(row), const Done());
      expect(backend.requests.last.path, '/v1/recordings/$clip');
      expect(backend.requests.last.body, row.toJson());
    });

    test('a recording of a withdrawn speaker is reported withdrawn', () async {
      await client.putSpeaker(speaker(alice).withdraw());
      expect(await client.putRecording(recording(clip, alice)), const Withdrawn());
    });
  });

  group('validations', () {
    Validation check(String validator) =>
        Validation(recording: clip, validator: validator, verdict: Verdict.bad, correctedText: 'other made-up words');

    test('a check of an unknown recording needs the recording first', () async {
      await client.putSpeaker(speaker(bryn));
      expect(await client.putValidation(check(bryn)), const NeedsParent('recording_unknown'));
    });

    test('a check is sent as its export row', () async {
      await client.putSpeaker(speaker(alice));
      await client.putSpeaker(speaker(bryn));
      await client.putRecording(recording(clip, alice));

      expect(await client.putValidation(check(bryn)), const Done());
      expect(backend.requests.last.path, '/v1/validations/$clip/$bryn');
      expect(backend.requests.last.body, check(bryn).toJson());
    });

    test('a check by an unknown validator needs the validator first', () async {
      await client.putSpeaker(speaker(alice));
      await client.putRecording(recording(clip, alice));
      expect(await client.putValidation(check(bryn)), const NeedsParent('speaker_unknown'));
    });

    test('a check by a withdrawn validator is reported withdrawn', () async {
      await client.putSpeaker(speaker(alice));
      await client.putRecording(recording(clip, alice));
      await client.putSpeaker(speaker(bryn).withdraw());
      expect(await client.putValidation(check(bryn)), const Withdrawn());
    });

    test('a speaker checking their own recording is refused', () async {
      await client.putSpeaker(speaker(alice));
      await client.putRecording(recording(clip, alice));
      expect(await client.putValidation(check(alice)), const Failed('consent_refused'));
    });
  });

  group('audio', () {
    setUp(() async {
      await client.putSpeaker(speaker(alice, consentAudio: true));
      await client.putRecording(recording(clip, alice));
    });

    test('recording audio is sent whole with its digest', () async {
      final bytes = silentWav();
      expect(await client.putRecordingAudio(clip, wav('clip', bytes)), const Done());

      final request = backend.requests.last;
      expect((request.method, request.path), ('PUT', '/v1/recordings/$clip/audio'));
      expect(request.headers['content-type'], 'audio/wav');
      expect(request.headers['content-length'], '${bytes.length}');
      expect(request.headers['content-sha256'], sha256.convert(bytes).toString());
      expect(request.body, bytes);
      expect(backend.recordingAudio[clip], sha256.convert(bytes).toString());
    });

    test('audio the server already holds is done, whether or not it is the same', () async {
      await client.putRecordingAudio(clip, wav('clip', silentWav()));
      expect(await client.putRecordingAudio(clip, wav('clip', silentWav())), const Done());
      expect(await client.putRecordingAudio(clip, wav('other', silentWav(seconds: 1.2))), const Done());
      expect(backend.answers.skip(2).map((answer) => answer.status), [201, 200, 409]);
    });

    test('audio of an unknown recording needs the recording first', () async {
      const unknown = '9e8d7c6b-5a4f-4e3d-8c2b-1a0f9e8d7c6b';
      expect(await client.putRecordingAudio(unknown, wav('clip', silentWav())), const NeedsParent('recording_unknown'));
    });

    test('spoken consent is sent whole with its digest', () async {
      final bytes = silentWav(seconds: 2);
      expect(await client.putConsentAudio(alice, wav('consent', bytes)), const Done());

      final request = backend.requests.last;
      expect((request.method, request.path), ('PUT', '/v1/speakers/$alice/consent-audio'));
      expect(request.headers['content-sha256'], sha256.convert(bytes).toString());
      expect(backend.consentAudio[alice], sha256.convert(bytes).toString());
    });

    test('spoken consent of a withdrawn speaker is reported withdrawn', () async {
      await client.putSpeaker(speaker(alice).withdraw());
      expect(await client.putConsentAudio(alice, wav('consent', silentWav())), const Withdrawn());
    });

    test('a missing audio file fails without asking the server', () async {
      final asked = backend.requests.length;
      expect(await client.putRecordingAudio(clip, File('${root.path}/gone.wav')), const Failed('missing_audio'));
      expect(backend.requests, hasLength(asked));
    });

    test('an empty audio file fails as damaged without asking the server', () async {
      final asked = backend.requests.length;
      expect(await client.putRecordingAudio(clip, wav('empty', Uint8List(0))), const Failed('invalid_audio'));
      expect(backend.requests, hasLength(asked));
    });

    test('audio over the limit fails without asking the server', () async {
      final asked = backend.requests.length;
      final large = wav('large', Uint8List(1048577));
      expect(await client.putRecordingAudio(clip, large), const Failed('too_large'));
      expect(backend.requests, hasLength(asked));
    });

    test('audio of a recording another phone uploaded fails', () async {
      final other = SyncClient((server: backend.url, token: backend.issueToken()));
      addTearDown(other.close);
      await other.putSpeaker(speaker(bryn));
      const theirs = '9e8d7c6b-5a4f-4e3d-8c2b-1a0f9e8d7c6b';
      await other.putRecording(recording(theirs, bryn));

      expect(await client.putRecordingAudio(theirs, wav('clip', silentWav())), const Failed('owned_elsewhere'));
    });

    test('spoken consent for a speaker with none on record fails', () async {
      await client.putSpeaker(speaker(bryn));
      expect(await client.putConsentAudio(bryn, wav('consent', silentWav())), const Failed('invalid'));
    });

    test('audio the server finds damaged fails', () async {
      expect(await client.putRecordingAudio(clip, wav('noise', Uint8List(64))), const Failed('invalid_audio'));
    });
  });

  group('device check', () {
    const number = '0123456789abcdef0123456789abcdef';

    test('a phone the server accepts is done, with the server\'s restore number', () async {
      backend.restoreNumber = number;
      expect(await client.checkDevice(), (outcome: const Done(), restoreNumber: number));

      final request = backend.requests.single;
      expect((request.method, request.path), ('GET', '/v1/device'));
      expect(request.authorisation, 'Bearer ${client.credentials.token}');
    });

    test('a restore number not in the device API\'s format is none', () async {
      for (final malformed in ['0123456789ABCDEF0123456789ABCDEF', '0123456789abcdef', '${number}0', 'not a number']) {
        backend.restoreNumber = malformed;
        expect(await client.checkDevice(), (outcome: const Done(), restoreNumber: null), reason: malformed);
      }
    });

    test('an answer without a restore number has none', () async {
      backend.restoreNumber = null;
      expect(await client.checkDevice(), (outcome: const Done(), restoreNumber: null));
    });

    test('a restore number sent twice is none', () async {
      backend.reply(204, headers: {'rlp-restore-number': '$number, $number'});
      expect(await client.checkDevice(), (outcome: const Done(), restoreNumber: null));
    });

    test('a revoked token is unauthorised', () async {
      backend.revokeAll();
      expect((await client.checkDevice()).outcome, const Unauthorised());
    });

    test('429 is retried after the time the server asks for', () async {
      backend.reply(429, body: {'error': 'rate_limited', 'message': 'Refused.'}, headers: {'retry-after': '30'});
      expect((await client.checkDevice()).outcome, const RetryLater(Duration(seconds: 30)));
    });

    test('a server error is retried later', () async {
      backend.reply(503, body: 'Unavailable');
      expect((await client.checkDevice()).outcome, const RetryLater(null));
    });

    test('a success that is not the server\'s answer is retried later, as a captive portal sends one', () async {
      backend.reply(200, body: '<html>Sign in to the Wi-Fi</html>');
      expect((await client.checkDevice()).outcome, const RetryLater(null));
    });

    test('an unreachable server is retried later', () async {
      await backend.stop();
      expect(await client.checkDevice(), (outcome: const RetryLater(null), restoreNumber: null));
    });
  });

  group('every answer in the contract', () {
    Future<SyncOutcome> answer(int status, {Object? body, Map<String, String> headers = const {}}) {
      backend.reply(status, body: body, headers: headers);
      return client.putSpeaker(speaker(alice));
    }

    Map<String, Object?> error(String code) => {'error': code, 'message': 'Refused.'};

    test('a revoked token is unauthorised', () async {
      backend.tokens.clear();
      expect(await client.putSpeaker(speaker(alice)), const Unauthorised());
    });

    test('a revoked token past the server\'s limit on failed authentications is still unauthorised', () async {
      backend.revokeAll();
      backend.failedAuthentications.addAll(List.filled(10, DateTime.now()));
      expect(await client.putSpeaker(speaker(alice)), const Unauthorised());
    });

    test('a token the server does not know, past its limit on failed authentications, is retried later', () async {
      backend.tokens.clear();
      backend.failedAuthentications.addAll(List.filled(10, DateTime.now()));
      expect(await client.putSpeaker(speaker(alice)), isA<RetryLater>());
    });

    final failures = {
      400: 'bad_json',
      404: 'not_found',
      409: 'owned_elsewhere',
      413: 'too_large',
      415: 'unsupported_media_type',
      422: 'unknown_field',
    };

    test('422 consent_refused fails with its code', () async {
      expect(await answer(422, body: error('consent_refused')), const Failed('consent_refused'));
    });
    for (final MapEntry(key: status, value: code) in failures.entries) {
      test('$status $code fails with its code', () async {
        expect(await answer(status, body: error(code)), Failed(code));
      });
    }

    test('an answer outside the contract fails with its status', () async {
      expect(await answer(405, body: 'Method not allowed'), const Failed('http_405'));
    });

    test('409 audio_exists is done', () async {
      expect(await answer(409, body: error('audio_exists')), const Done());
    });

    test('409 speaker_unknown and recording_unknown need the parent first', () async {
      expect(await answer(409, body: error('speaker_unknown')), const NeedsParent('speaker_unknown'));
      expect(await answer(409, body: error('recording_unknown')), const NeedsParent('recording_unknown'));
    });

    test('410 speaker_withdrawn is withdrawn', () async {
      expect(await answer(410, body: error('speaker_withdrawn')), const Withdrawn());
    });

    test('429 is retried after the time the server asks for', () async {
      expect(
        await answer(429, body: error('rate_limited'), headers: {'retry-after': '30'}),
        const RetryLater(Duration(seconds: 30)),
      );
    });

    test('a server error is retried later', () async {
      expect(await answer(503, body: 'Unavailable'), const RetryLater(null));
    });

    test('a redirect is retried later, as a captive portal sends one', () async {
      expect(await answer(302, headers: {'location': 'http://portal.example/'}), const RetryLater(null));
    });

    test('a success that is not the server\'s answer is retried later, as a captive portal sends one', () async {
      expect(await answer(200, body: '<html>Sign in to the Wi-Fi</html>'), const RetryLater(null));
    });

    test('an unreachable server is retried later', () async {
      await backend.stop();
      expect(await client.putSpeaker(speaker(alice)), const RetryLater(null));
    });

    test('a server that does not answer in time is retried later', () async {
      final impatient = SyncClient(client.credentials, timeout: const Duration(milliseconds: 200));
      addTearDown(impatient.close);
      backend.silent = true;
      expect(await impatient.putSpeaker(speaker(alice)), const RetryLater(null));
    });
  });
}
