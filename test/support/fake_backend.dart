import 'dart:convert';
import 'dart:io';

/// One request as the fake backend saw it.
typedef SeenRequest = ({String method, String path, String? authorisation, Object? body});

/// A canned reply that replaces the fake's own handling of the next request.
typedef CannedReply = ({int status, Map<String, Object?>? body, Map<String, String> headers});

/// An in-process backend that follows the device API in rlp-backend's
/// `docs/api.md`, served under `/rlp` so callers must keep the server's path.
class FakeBackend {
  FakeBackend._(this._server) : url = Uri.parse('http://127.0.0.1:${_server.port}/rlp');

  static Future<FakeBackend> start() async {
    final backend = FakeBackend._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    backend._server.listen(backend._handle);
    return backend;
  }

  final HttpServer _server;

  /// Enrolment codes not yet redeemed.
  final codes = <String>{};

  /// Device tokens issued and not revoked.
  final tokens = <String>{};

  final requests = <SeenRequest>[];
  final _canned = <CannedReply>[];
  var _issued = 0;

  final Uri url;

  /// Answers the next request with [status] and an error [body], whatever it asks.
  void reply(int status, {Map<String, Object?>? body, Map<String, String> headers = const {}}) =>
      _canned.add((status: status, body: body, headers: headers));

  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final text = await utf8.decodeStream(request);
    final path = request.uri.path.replaceFirst('/rlp', '');
    request.response.headers.contentType = ContentType.json;
    requests.add((
      method: request.method,
      path: path,
      authorisation: request.headers.value(HttpHeaders.authorizationHeader),
      body: text.isEmpty ? null : jsonDecode(text),
    ));
    if (_canned.isNotEmpty) {
      final canned = _canned.removeAt(0);
      canned.headers.forEach(request.response.headers.set);
      return _send(request, canned.status, canned.body);
    }
    final route = '${request.method} $path';
    if (route == 'POST /v1/enrolments/redeem') return _redeem(request, requests.last.body);
    if (!_authorised(request)) return _send(request, 401, _error('unauthorised'));
    if (route == 'GET /v1/device') return _send(request, 204, null);
    if (route == 'DELETE /v1/device') {
      tokens.remove(_bearer(request));
      return _send(request, 204, null);
    }
    return _send(request, 404, _error('not_found'));
  }

  Future<void> _redeem(HttpRequest request, Object? body) {
    final code = body is Map ? body['code'] : null;
    if (!codes.remove(code)) return _send(request, 401, _error('unauthorised'));
    final token = 'rlpd_${'$_issued'.padLeft(43, 'A')}';
    _issued++;
    tokens.add(token);
    return _send(request, 201, {'device_token': token});
  }

  bool _authorised(HttpRequest request) => tokens.contains(_bearer(request));

  String? _bearer(HttpRequest request) =>
      request.headers.value(HttpHeaders.authorizationHeader)?.replaceFirst('Bearer ', '');

  Future<void> _send(HttpRequest request, int status, Map<String, Object?>? body) async {
    request.response.statusCode = status;
    if (body != null) request.response.write(jsonEncode(body));
    await request.response.close();
  }
}

Map<String, Object?> _error(String code) => {'error': code, 'message': 'Refused.'};
