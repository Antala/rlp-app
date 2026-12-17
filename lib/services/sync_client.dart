import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../data/backend_link.dart';
import '../domain/recording.dart';
import '../domain/speaker.dart';
import '../domain/validation.dart';

/// What to do next with an item after offering it to the server.
sealed class SyncOutcome {
  const SyncOutcome();
}

/// The server holds the item as sent.
class Done extends SyncOutcome {
  const Done();

  @override
  bool operator ==(Object other) => other is Done;

  @override
  int get hashCode => (Done).hashCode;

  @override
  String toString() => 'Done()';
}

/// The server does not know the speaker or recording the item belongs to, as
/// named by [code]: send that first.
class NeedsParent extends SyncOutcome {
  const NeedsParent(this.code);

  final String code;

  @override
  bool operator ==(Object other) => other is NeedsParent && other.code == code;

  @override
  int get hashCode => Object.hash(NeedsParent, code);

  @override
  String toString() => 'NeedsParent($code)';
}

/// The speaker the item belongs to has withdrawn on the server.
class Withdrawn extends SyncOutcome {
  const Withdrawn();

  @override
  bool operator ==(Object other) => other is Withdrawn;

  @override
  int get hashCode => (Withdrawn).hashCode;

  @override
  String toString() => 'Withdrawn()';
}

/// The server refused the item, for the reason [code]; sending it again as it is will not help.
class Failed extends SyncOutcome {
  const Failed(this.code);

  final String code;

  @override
  bool operator ==(Object other) => other is Failed && other.code == code;

  @override
  int get hashCode => Object.hash(Failed, code);

  @override
  String toString() => 'Failed($code)';
}

/// The item may succeed later: no sooner than [after] when the server said so.
class RetryLater extends SyncOutcome {
  const RetryLater(this.after);

  final Duration? after;

  @override
  bool operator ==(Object other) => other is RetryLater && other.after == after;

  @override
  int get hashCode => Object.hash(RetryLater, after);

  @override
  String toString() => 'RetryLater($after)';
}

/// The server no longer accepts this phone's token.
class Unauthorised extends SyncOutcome {
  const Unauthorised();

  @override
  bool operator ==(Object other) => other is Unauthorised;

  @override
  int get hashCode => (Unauthorised).hashCode;

  @override
  String toString() => 'Unauthorised()';
}

/// Sends export rows and audio to the backend, one request per item.
class SyncClient {
  SyncClient(this.credentials, {HttpClient? client, this.timeout = const Duration(seconds: 60)})
    : _http = client ?? (HttpClient()..connectionTimeout = connectTimeout),
      _ownsClient = client == null;

  final DeviceCredentials credentials;

  /// Bounds each request, from connecting to the end of the answer.
  final Duration timeout;

  final HttpClient _http;
  final bool _ownsClient;
  var _closed = false;

  Future<SyncOutcome> putSpeaker(Speaker speaker) => _putRow(['speakers', speaker.id], speaker.toJson());

  Future<SyncOutcome> putRecording(Recording recording) => _putRow(['recordings', recording.id], recording.toJson());

  Future<SyncOutcome> putValidation(Validation validation) =>
      _putRow(['validations', validation.recording, validation.validator], validation.toJson());

  Future<SyncOutcome> putRecordingAudio(String recordingId, File audio) =>
      _putAudio(['recordings', recordingId, 'audio'], audio);

  Future<SyncOutcome> putConsentAudio(String speakerId, File audio) =>
      _putAudio(['speakers', speakerId, 'consent-audio'], audio);

  /// Asks whether the server still accepts this phone, and for the server's
  /// restore number: null when the answer carries none in the device API's format.
  Future<({SyncOutcome outcome, String? restoreNumber})> checkDevice() async {
    final answer = await _exchange('GET', ['device']);
    if (answer == null) return (outcome: const RetryLater(null), restoreNumber: null);
    final outcome = answer.status == 204 ? const Done() : _outcomeOf(answer);
    return (outcome: outcome, restoreNumber: _restoreNumberOf(answer.headers));
  }

  /// Sends nothing more: a request not yet started is dropped.
  void close() {
    _closed = true;
    if (_ownsClient) _http.close(force: true);
  }

  Future<SyncOutcome> _putRow(List<String> path, Map<String, dynamic> row) {
    final body = utf8.encode(jsonEncode(row));
    return _put(path, body, ContentType.json, const {});
  }

  Future<SyncOutcome> _putAudio(List<String> path, File audio) async {
    final Uint8List bytes;
    try {
      bytes = await audio.readAsBytes();
    } on FileSystemException {
      return const Failed('missing_audio');
    }
    if (bytes.isEmpty) return const Failed('invalid_audio');
    if (bytes.length > _maxAudioBytes) return const Failed('too_large');
    return _put(path, bytes, ContentType('audio', 'wav'), {'Content-SHA256': sha256.convert(bytes).toString()});
  }

  Future<SyncOutcome> _put(List<String> path, List<int> body, ContentType type, Map<String, String> headers) async {
    final answer = await _exchange('PUT', path, body: body, type: type, headers: headers);
    return answer == null ? const RetryLater(null) : _outcomeOf(answer);
  }

  /// Sends one request and reads the whole answer, or returns null when
  /// closed or when the server cannot be reached in time.
  Future<_Answer?> _exchange(
    String method,
    List<String> path, {
    List<int> body = const [],
    ContentType? type,
    Map<String, String> headers = const {},
  }) async {
    final server = credentials.server;
    final url = server.replace(pathSegments: [...server.pathSegments, 'v1', ...path]);
    if (_closed) return null;
    try {
      return await _send(method, url, body, type, headers).timeout(timeout);
    } on IOException {
      return null;
    } on TimeoutException {
      return null;
    }
  }

  Future<_Answer> _send(String method, Uri url, List<int> body, ContentType? type, Map<String, String> headers) async {
    final request = await _http.openUrl(method, url);
    request.followRedirects = false;
    request.headers
      ..contentType = type
      ..contentLength = body.length
      ..set(HttpHeaders.authorizationHeader, 'Bearer ${credentials.token}');
    headers.forEach(request.headers.set);
    request.add(body);
    final response = await request.close();
    return (status: response.statusCode, body: await utf8.decodeStream(response), headers: response.headers);
  }
}

typedef _Answer = ({int status, String body, HttpHeaders headers});

/// The largest audio file the server accepts.
const _maxAudioBytes = 1048576;

/// Maps the server's answer to what to do next, as the device API's status table says.
SyncOutcome _outcomeOf(_Answer answer) {
  final _Answer(:status, :body) = answer;
  final code = _errorCode(body);
  return switch (status) {
    200 || 201 => _isResult(body) ? const Done() : const RetryLater(null),
    401 => const Unauthorised(),
    409 when code == 'audio_exists' => const Done(),
    409 when code == 'speaker_unknown' || code == 'recording_unknown' => NeedsParent(code!),
    410 => const Withdrawn(),
    429 => RetryLater(_seconds(answer.headers.value(HttpHeaders.retryAfterHeader))),
    >= 500 || < 400 => const RetryLater(null),
    _ => Failed(code ?? 'http_$status'),
  };
}

const _results = {'stored', 'unchanged', 'withdrawn'};

bool _isResult(String body) => _results.contains(_field(body, 'result'));

String? _errorCode(String body) => _field(body, 'error');

String? _field(String body, String name) {
  try {
    final json = jsonDecode(body);
    return json is Map<String, dynamic> && json[name] is String ? json[name] as String : null;
  } on FormatException {
    return null;
  }
}

Duration? _seconds(String? header) {
  final seconds = int.tryParse(header ?? '');
  return seconds == null || seconds < 0 ? null : Duration(seconds: seconds);
}

final _restoreNumber = RegExp(r'^[0-9a-f]{32}$');

String? _restoreNumberOf(HttpHeaders headers) => switch (headers['rlp-restore-number']) {
  [final number] when _restoreNumber.hasMatch(number) => number,
  _ => null,
};
