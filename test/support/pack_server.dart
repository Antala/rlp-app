import 'dart:io';

/// Answers one request in place of serving the file.
typedef PackReply = Future<void> Function(HttpRequest request);

/// An in-process server publishing a pack directory under `/v1/pack/`, as rlp-backend does.
class PackServer {
  PackServer._(this._server, this.directory) : base = Uri.parse('http://127.0.0.1:${_server.port}');

  static Future<PackServer> start(Directory directory) async {
    final server = PackServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0), directory);
    server._server.listen(server._handle);
    return server;
  }

  final HttpServer _server;

  /// The directory served, with `pack.json` at its root.
  final Directory directory;

  /// Replies that replace serving a path under `/v1/pack/`.
  final replies = <String, PackReply>{};

  /// Every path asked for under `/v1/pack/`, in order.
  final requested = <String>[];

  /// The server's base address, as a join code gives it.
  final Uri base;

  /// The address of the pack's `pack.json`.
  Uri get url => base.resolve('/v1/pack/pack.json');

  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    const prefix = '/v1/pack/';
    final path = request.uri.path;
    if (!path.startsWith(prefix)) return _status(request, HttpStatus.notFound);
    final relative = path.substring(prefix.length);
    requested.add(relative);
    final reply = replies[relative];
    if (reply != null) return reply(request);
    final file = File('${directory.path}/$relative');
    if (relative.contains('..') || !file.existsSync()) return _status(request, HttpStatus.notFound);
    request.response.contentLength = file.lengthSync();
    await request.response.addStream(file.openRead());
    await request.response.close();
  }
}

Future<void> _status(HttpRequest request, int status) async {
  request.response.statusCode = status;
  await request.response.close();
}

/// Answers with [status] and nothing else.
PackReply replyStatus(int status) =>
    (request) => _status(request, status);

/// Redirects to [location].
PackReply redirectTo(Uri location) => (request) async {
  request.response.statusCode = HttpStatus.found;
  request.response.headers.set(HttpHeaders.locationHeader, '$location');
  await request.response.close();
};

/// Answers with [bytes].
PackReply replyBytes(List<int> bytes) => (request) async {
  request.response.contentLength = bytes.length;
  request.response.add(bytes);
  await request.response.close();
};

/// Promises [bytes] but sends only the first half before closing the connection.
PackReply dropAfterHalf(List<int> bytes) => (request) async {
  request.response.contentLength = bytes.length;
  final socket = await request.response.detachSocket();
  socket.add(bytes.sublist(0, bytes.length ~/ 2));
  await socket.flush();
  socket.destroy();
};

/// Promises [bytes], sends the first half, then sends nothing more until the server stops.
PackReply stallAfterHalf(List<int> bytes) => (request) async {
  request.response.contentLength = bytes.length;
  request.response.add(bytes.sublist(0, bytes.length ~/ 2));
  await request.response.flush();
};

/// Runs [body] with real HTTP clients, which a Flutter test binding otherwise replaces with ones answering 400.
Future<T> withRealHttp<T>(Future<T> Function() body) => HttpOverrides.runWithHttpOverrides(body, _RealHttp());

class _RealHttp extends HttpOverrides {}
