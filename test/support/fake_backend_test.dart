import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';
import 'wav_fixture.dart';

/// The fake's answers to requests the app's client never sends, held to rlp-backend's `docs/api.md`.
void main() {
  late FakeBackend backend;
  late HttpClient http;
  late String token;

  const alice = 'spk-0a1b2c';
  const clip = '4f1c2b7e-0d3a-4c5e-9f6a-1b2c3d4e5f60';

  Map<String, Object?> speakerRow({bool consentAudio = true, List<String> scopes = const ['training']}) => {
    'speaker': alice,
    'variety': 'kyu',
    'scopes': scopes,
    'consent_audio': consentAudio ? 'consent/$alice.wav' : null,
    'consented_on': '2026-12-14',
    'consent_version': 'demo-1',
    'withdrawn': false,
  };

  Map<String, Object?> recordingRow() => {
    'id': clip,
    'audio': 'audio/$clip.wav',
    'language': 'kyu',
    'script': 'Kali',
    'text': 'made-up words',
    'text_status': 'transcribed',
    'english': null,
    'mode': 'free',
    'prompt_id': null,
    'speaker': alice,
    'duration_s': 1.0,
    'sample_rate': 16000,
    'recorded_on': '2026-12-14',
    'app_version': '1.0.0',
  };

  Future<(int, Object?)> put(String path, List<int> body, {Map<String, String?> headers = const {}}) async {
    final request = await http.putUrl(backend.url.replace(path: '${backend.url.path}$path'));
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    for (final MapEntry(:key, :value) in headers.entries) {
      if (value != null) request.headers.set(key, value);
    }
    if (!headers.containsKey('content-length')) request.headers.contentLength = body.length;
    request.add(body);
    final response = await request.close();
    final text = await utf8.decodeStream(response);
    return (response.statusCode, text.isEmpty ? null : jsonDecode(text));
  }

  Future<(int, Object?)> putJson(String path, Map<String, Object?> row) =>
      put(path, utf8.encode(jsonEncode(row)), headers: {'content-type': 'application/json'});

  Future<(int, Object?)> putAudio(
    String path,
    List<int> bytes, {
    String? digest,
    bool sendDigest = true,
    bool chunked = false,
  }) => put(
    path,
    bytes,
    headers: {
      'content-type': 'audio/wav',
      'content-sha256': sendDigest ? (digest ?? sha256.convert(bytes).toString()) : null,
      if (chunked) 'transfer-encoding': 'chunked',
      if (chunked) 'content-length': null,
    },
  );

  String? errorOf(Object? body) => (body as Map<String, dynamic>)['error'] as String?;

  setUp(() async {
    backend = await FakeBackend.start();
    http = HttpClient();
    token = backend.issueToken();
  });

  tearDown(() async {
    http.close(force: true);
    await backend.stop();
  });

  test('an unknown endpoint is not_found', () async {
    final (status, body) = await putJson('/v1/devices/$alice', speakerRow());
    expect((status, errorOf(body)), (404, 'not_found'));
  });

  test('a speaker row with no scope is consent_refused before tombstones and ownership', () async {
    backend.tombstones.add(alice);
    backend.owners[alice] = backend.issueToken();
    final (status, body) = await putJson('/v1/speakers/$alice', speakerRow(consentAudio: false, scopes: []));
    expect((status, errorOf(body)), (422, 'consent_refused'));
  });

  test('a speaker row allowing only the phrasebook is consent_refused', () async {
    final (status, body) = await putJson('/v1/speakers/$alice', speakerRow(scopes: ['phrasebook']));
    expect((status, errorOf(body)), (422, 'consent_refused'));
    expect(backend.speakers, isEmpty);
  });

  test('a recording whose stored speaker allowed neither training nor share is consent_refused', () async {
    backend.speakers[alice] = speakerRow(consentAudio: false, scopes: ['phrasebook']);
    backend.owners[alice] = token;
    final (status, body) = await putJson('/v1/recordings/$clip', recordingRow());
    expect((status, errorOf(body)), (422, 'consent_refused'));
  });

  test('past 10 failed authentications a minute, a bad token is rate_limited, and a valid one is not', () async {
    final valid = token;
    token = 'rlpd_${'Z' * 43}';
    for (var i = 0; i < 10; i++) {
      expect((await putJson('/v1/speakers/$alice', speakerRow())).$1, 401);
    }
    final (status, body) = await putJson('/v1/speakers/$alice', speakerRow());
    expect((status, errorOf(body)), (429, 'rate_limited'));
    expect(backend.answers.last.headers['retry-after'], isNotNull);

    token = valid;
    expect((await putJson('/v1/speakers/$alice', speakerRow())).$1, 200);
  });

  group('audio headers are checked before the parent row', () {
    const unknownClip = '9e8d7c6b-5a4f-4e3d-8c2b-1a0f9e8d7c6b';

    test('an empty body is invalid_audio', () async {
      final (status, body) = await putAudio('/v1/recordings/$unknownClip/audio', const []);
      expect((status, errorOf(body)), (422, 'invalid_audio'));
    });

    test('a body with no length is invalid_audio', () async {
      final (status, body) = await putAudio('/v1/recordings/$unknownClip/audio', silentWav(), chunked: true);
      expect((status, errorOf(body)), (422, 'invalid_audio'));
    });

    test('a missing digest is invalid_audio', () async {
      final (status, body) = await putAudio('/v1/recordings/$unknownClip/audio', silentWav(), sendDigest: false);
      expect((status, errorOf(body)), (422, 'invalid_audio'));
    });

    test('a digest that is not 64 lowercase hex digits is invalid_audio', () async {
      final bytes = silentWav();
      final upper = sha256.convert(bytes).toString().toUpperCase();
      final (status, body) = await putAudio('/v1/recordings/$unknownClip/audio', bytes, digest: upper);
      expect((status, errorOf(body)), (422, 'invalid_audio'));
    });
  });

  test('spoken consent the speaker row does not name is invalid consent_audio', () async {
    await putJson('/v1/speakers/$alice', speakerRow(consentAudio: false));
    final (status, body) = await putAudio('/v1/speakers/$alice/consent-audio', silentWav());
    expect((status, errorOf(body), (body! as Map)['field']), (422, 'invalid', 'consent_audio'));
  });

  test('a speaker row that drops consent_audio loses the stored spoken consent', () async {
    await putJson('/v1/speakers/$alice', speakerRow());
    await putAudio('/v1/speakers/$alice/consent-audio', silentWav());

    await putJson('/v1/speakers/$alice', speakerRow(consentAudio: false));
    expect(backend.consentAudio, isEmpty);

    await putJson('/v1/speakers/$alice', speakerRow());
    final (status, _) = await putAudio('/v1/speakers/$alice/consent-audio', silentWav(seconds: 2));
    expect(status, 201);
  });

  test('audio already stored is answered from the digest alone', () async {
    await putJson('/v1/speakers/$alice', speakerRow());
    await putJson('/v1/recordings/$clip', recordingRow());
    final bytes = silentWav();
    expect((await putAudio('/v1/recordings/$clip/audio', bytes)).$1, 201);
    expect((await putAudio('/v1/recordings/$clip/audio', bytes)).$1, 200);
    final (status, body) = await putAudio('/v1/recordings/$clip/audio', silentWav(seconds: 1.2));
    expect((status, errorOf(body)), (409, 'audio_exists'));
  });
}
