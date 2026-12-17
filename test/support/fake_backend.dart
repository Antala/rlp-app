import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// One request as the fake backend saw it.
typedef SeenRequest = ({String method, String path, String? authorisation, Object? body, Map<String, String?> headers});

/// A canned reply that replaces the fake's own handling of the next request with its method, or of any.
typedef CannedReply = ({String? method, int status, Object? body, Map<String, String> headers});

/// An in-process backend that follows the device API in rlp-backend's
/// `docs/api.md`, served under `/rlp` so callers must keep the server's path.
///
/// It checks what decides the client's next step (ownership, parents,
/// withdrawal, consent, digests) and leaves the field formats to the real server.
class FakeBackend {
  FakeBackend._(this._server) : url = Uri.parse('http://127.0.0.1:${_server.port}/rlp');

  static Future<FakeBackend> start() async {
    final backend = FakeBackend._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    backend._server.listen(backend._handle);
    return backend;
  }

  final HttpServer _server;
  final Uri url;

  /// Enrolment codes not yet redeemed.
  final codes = <String>{};

  /// Device tokens issued and not revoked.
  final tokens = <String>{};

  final speakers = <String, Map<String, dynamic>>{};
  final recordings = <String, Map<String, dynamic>>{};

  /// Validations by `<recording>/<validator>`.
  final validations = <String, Map<String, dynamic>>{};

  /// Withdrawn speaker ids.
  final tombstones = <String>{};

  /// The sha256 of stored audio, by recording id and by speaker id.
  final recordingAudio = <String, String>{};
  final consentAudio = <String, String>{};

  /// The token that first uploaded each speaker, recording and validation.
  final owners = <String, String>{};

  final requests = <SeenRequest>[];

  /// The status, body and headers of each answer sent.
  final answers = <({int status, Object? body, Map<String, String> headers})>[];

  /// Device tokens revoked, by the phone leaving or by [revokeAll].
  final revokedTokens = <String?>{};

  /// When each request with a missing or unknown token came.
  final failedAuthentications = <DateTime>[];
  final _canned = <CannedReply>[];
  var _issued = 0;

  /// Whether requests are left unanswered.
  var silent = false;

  /// Sent on every answer to a valid device token, as the server's
  /// `RLP-Restore-Number`; none when null.
  String? restoreNumber = _randomRestoreNumber();

  /// Answers the next request with [method], or the next request whatever it
  /// asks when [method] is null, with [status] and [body].
  void reply(int status, {String? method, Object? body, Map<String, String> headers = const {}}) =>
      _canned.add((method: method, status: status, body: body, headers: headers));

  /// Loses every row, every withdrawal and all audio, as restoring a backup
  /// older than all of them does, and draws a new restore number.
  void restore() {
    for (final rows in [speakers, recordings, validations]) {
      rows.clear();
    }
    tombstones.clear();
    recordingAudio.clear();
    consentAudio.clear();
    owners.clear();
    restoreNumber = _randomRestoreNumber();
  }

  /// Issues a token as if another phone had joined.
  String issueToken() {
    final token = 'rlpd_${'$_issued'.padLeft(43, 'A')}';
    _issued++;
    tokens.add(token);
    return token;
  }

  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final bytes = await request.fold<List<int>>([], (all, chunk) => all..addAll(chunk));
    final path = request.uri.path.replaceFirst('/rlp', '');
    final json = request.headers.contentType?.mimeType == 'application/json';
    requests.add((
      method: request.method,
      path: path,
      authorisation: request.headers.value(HttpHeaders.authorizationHeader),
      body: json && bytes.isNotEmpty ? jsonDecode(utf8.decode(bytes)) : (bytes.isEmpty ? null : bytes),
      headers: {
        for (final name in ['content-type', 'content-length', 'content-sha256']) name: request.headers.value(name),
      },
    ));
    if (silent) return;
    final canned = _canned.indexWhere((canned) => (canned.method ?? request.method) == request.method);
    if (canned >= 0) {
      final (method: _, :status, :body, :headers) = _canned.removeAt(canned);
      return _send(request, status, body, headers);
    }
    final token = _bearer(request);
    if (revokedTokens.contains(token)) {
      final (status, body) = _error(401, 'unauthorised');
      return _send(request, status, body);
    }
    if (!(request.method == 'POST' && path == '/v1/enrolments/redeem') && !tokens.contains(token)) {
      return _refuseAuthentication(request);
    }
    final (status, body) = _route(request.method, path, token, requests.last.body, bytes);
    final number = restoreNumber;
    if (!tokens.contains(token) || number == null) return _send(request, status, body);
    return _send(request, status, body, {'rlp-restore-number': number});
  }

  /// Revokes every device token issued so far.
  void revokeAll() {
    revokedTokens.addAll(tokens);
    tokens.clear();
  }

  /// Answers 401, or 429 past 10 failed authentications a minute in total. A revoked token never counts.
  Future<void> _refuseAuthentication(HttpRequest request) {
    final now = DateTime.now();
    failedAuthentications
      ..removeWhere((at) => now.difference(at) >= const Duration(minutes: 1))
      ..add(now);
    if (failedAuthentications.length <= 10) {
      final (status, body) = _error(401, 'unauthorised');
      return _send(request, status, body);
    }
    final (status, body) = _error(429, 'rate_limited');
    return _send(request, status, body, {'retry-after': '60'});
  }

  (int, Object?) _route(String method, String path, String? token, Object? body, List<int> bytes) {
    if (method == 'POST' && path == '/v1/enrolments/redeem') return _redeem(body);
    final device = token!;
    final segments = path.split('/').skip(1).toList();
    if (method == 'GET' && path == '/v1/device') return (204, null);
    if (method == 'DELETE' && path == '/v1/device') {
      tokens.remove(device);
      revokedTokens.add(device);
      return (204, null);
    }
    if (method != 'PUT') return _error(404, 'not_found');
    return switch (segments) {
      ['v1', 'speakers', final id] => _putSpeaker(device, id, body),
      ['v1', 'recordings', final id] => _putRecording(device, id, body),
      ['v1', 'validations', final recording, final validator] => _putValidation(device, recording, validator, body),
      ['v1', 'recordings', final id, 'audio'] => _putRecordingAudio(device, id, bytes),
      ['v1', 'speakers', final id, 'consent-audio'] => _putConsentAudio(device, id, bytes),
      _ => _error(404, 'not_found'),
    };
  }

  (int, Object?) _redeem(Object? body) {
    final code = body is Map ? body['code'] : null;
    if (!codes.remove(code)) return _error(401, 'unauthorised');
    return (201, {'device_token': issueToken()});
  }

  (int, Object?) _putSpeaker(String device, String id, Object? body) {
    final refused = _refuseRow(body, _speakerFields, {'speaker': id});
    if (refused != null) return refused;
    final row = body as Map<String, dynamic>;
    final scopes = row['scopes'] as List;
    if (row['withdrawn'] != true && !scopes.contains('training') && !scopes.contains('share')) {
      return _error(422, 'consent_refused');
    }
    if (_ownedElsewhere(device, id)) return _error(409, 'owned_elsewhere');
    if (row['withdrawn'] == true) return _withdraw(device, id);
    if (tombstones.contains(id)) return _error(410, 'speaker_withdrawn');
    final known = speakers[id];
    if (known != null &&
        (known['variety'] != row['variety'] ||
            known['consented_on'] != row['consented_on'] ||
            known['consent_version'] != row['consent_version'])) {
      return _error(422, 'immutable');
    }
    if (row['consent_audio'] == null) consentAudio.remove(id);
    return _store(speakers, id, row, device);
  }

  (int, Object?) _withdraw(String device, String id) {
    speakers.remove(id);
    consentAudio.remove(id);
    final theirs = [
      for (final MapEntry(:key, :value) in recordings.entries)
        if (value['speaker'] == id) key,
    ];
    for (final recording in theirs) {
      recordings.remove(recording);
      recordingAudio.remove(recording);
    }
    validations.removeWhere((_, row) => theirs.contains(row['recording']) || row['validator'] == id);
    tombstones.add(id);
    owners.putIfAbsent(id, () => device);
    return (200, {'result': 'withdrawn'});
  }

  (int, Object?) _putRecording(String device, String id, Object? body) {
    final refused = _refuseRow(body, _recordingFields, {'id': id});
    if (refused != null) return refused;
    final row = body as Map<String, dynamic>;
    final speaker = row['speaker'] as String;
    final parent = _refuseSpeaker(device, speaker);
    if (parent != null) return parent;
    final scopes = speakers[speaker]!['scopes'] as List;
    if (!scopes.contains('training') && !scopes.contains('share')) return _error(422, 'consent_refused');
    if (_ownedElsewhere(device, id)) return _error(409, 'owned_elsewhere');
    final known = recordings[id];
    if (known != null && (known['speaker'] != speaker || known['recorded_on'] != row['recorded_on'])) {
      return _error(422, 'immutable');
    }
    return _store(recordings, id, row, device);
  }

  (int, Object?) _putValidation(String device, String recording, String validator, Object? body) {
    final refused = _refuseRow(body, _validationFields, {'recording': recording, 'validator': validator});
    if (refused != null) return refused;
    final checked = recordings[recording];
    if (checked == null) return _error(409, 'recording_unknown');
    if (_ownedElsewhere(device, recording)) return _error(409, 'owned_elsewhere');
    final parent = _refuseSpeaker(device, validator);
    if (parent != null) return parent;
    final speaker = speakers[checked['speaker']]!;
    if (validator == checked['speaker'] || !(speaker['scopes'] as List).contains('training')) {
      return _error(422, 'consent_refused');
    }
    return _store(validations, '$recording/$validator', body as Map<String, dynamic>, device);
  }

  (int, Object?) _putRecordingAudio(String device, String id, List<int> bytes) {
    final headers = _refuseAudioHeaders();
    if (headers != null) return headers;
    if (!recordings.containsKey(id)) return _error(409, 'recording_unknown');
    if (_ownedElsewhere(device, id)) return _error(409, 'owned_elsewhere');
    return _storeAudio(recordingAudio, id, bytes);
  }

  (int, Object?) _putConsentAudio(String device, String id, List<int> bytes) {
    final headers = _refuseAudioHeaders();
    if (headers != null) return headers;
    final parent = _refuseSpeaker(device, id);
    if (parent != null) return parent;
    if (speakers[id]!['consent_audio'] == null) return _error(422, 'invalid', field: 'consent_audio');
    return _storeAudio(consentAudio, id, bytes);
  }

  (int, Object?) _storeAudio(Map<String, String> stored, String id, List<int> bytes) {
    final digest = requests.last.headers['content-sha256']!;
    final known = stored[id];
    if (known == digest) return (200, {'result': 'unchanged'});
    if (known != null) return _error(409, 'audio_exists');
    if (sha256.convert(bytes).toString() != digest) return _error(422, 'invalid_audio');
    if (String.fromCharCodes(bytes.take(4)) != 'RIFF') return _error(422, 'invalid_audio');
    stored[id] = digest;
    return (201, {'result': 'stored'});
  }

  /// Refuses audio whose headers the server checks before the body, or returns null.
  (int, Object?)? _refuseAudioHeaders() {
    final headers = requests.last.headers;
    if (headers['content-type'] != 'audio/wav') return _error(415, 'unsupported_media_type');
    final length = int.tryParse(headers['content-length'] ?? '') ?? 0;
    if (length > 1048576) return _error(413, 'too_large');
    if (length == 0) return _error(422, 'invalid_audio');
    if (!_sha256Hex.hasMatch(headers['content-sha256'] ?? '')) return _error(422, 'invalid_audio');
    return null;
  }

  /// Refuses a speaker this device may not attach anything to, or returns null.
  (int, Object?)? _refuseSpeaker(String device, String id) {
    if (_ownedElsewhere(device, id)) return _error(409, 'owned_elsewhere');
    if (tombstones.contains(id)) return _error(410, 'speaker_withdrawn');
    if (!speakers.containsKey(id)) return _error(409, 'speaker_unknown');
    return null;
  }

  bool _ownedElsewhere(String device, String id) => (owners[id] ?? device) != device;

  (int, Object?) _store(Map<String, Map<String, dynamic>> rows, String id, Map<String, dynamic> row, String device) {
    owners.putIfAbsent(id, () => device);
    if (jsonEncode(rows[id]) == jsonEncode(row)) return (200, {'result': 'unchanged'});
    rows[id] = row;
    return (200, {'result': 'stored'});
  }

  String? _bearer(HttpRequest request) =>
      request.headers.value(HttpHeaders.authorizationHeader)?.replaceFirst('Bearer ', '');

  Future<void> _send(HttpRequest request, int status, Object? body, [Map<String, String> headers = const {}]) async {
    answers.add((status: status, body: body, headers: headers));
    request.response.statusCode = status;
    headers.forEach(request.response.headers.set);
    if (body is Map) {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(body));
    } else if (body is String) {
      request.response.headers.contentType = ContentType.html;
      request.response.write(body);
    }
    await request.response.close();
  }
}

const _speakerFields = {
  'speaker',
  'variety',
  'scopes',
  'consent_audio',
  'consented_on',
  'consent_version',
  'withdrawn',
};
const _recordingFields = {
  'id',
  'audio',
  'language',
  'script',
  'text',
  'text_status',
  'english',
  'mode',
  'prompt_id',
  'speaker',
  'duration_s',
  'sample_rate',
  'recorded_on',
  'app_version',
};
final _sha256Hex = RegExp(r'^[0-9a-f]{64}$');

String _randomRestoreNumber() {
  final random = Random();
  return List.generate(32, (_) => random.nextInt(16).toRadixString(16)).join();
}

const _validationFields = {'recording', 'validator', 'verdict', 'corrected_text'};

/// Refuses a body that is not exactly a row with [fields] whose ids match the path, or returns null.
(int, Object?)? _refuseRow(Object? body, Set<String> fields, Map<String, String> pathIds) {
  if (body is! Map<String, dynamic>) return _error(400, 'bad_json');
  final unknown = body.keys.where((key) => !fields.contains(key));
  if (unknown.isNotEmpty) return _error(422, 'unknown_field', field: unknown.first);
  final missing = fields.where((field) => !body.containsKey(field));
  if (missing.isNotEmpty) return _error(422, 'invalid', field: missing.first);
  for (final MapEntry(:key, :value) in pathIds.entries) {
    if (body[key] != value) return _error(422, 'invalid', field: key);
  }
  return null;
}

(int, Object?) _error(int status, String code, {String? field}) =>
    (status, {'error': code, 'message': 'Refused.', 'field': ?field});
