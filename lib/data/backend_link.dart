import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/join_code.dart';

/// Holds secrets where the platform keeps them out of backups.
abstract interface class SecretStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);
}

/// The iOS Keychain, readable once the phone has been unlocked since starting
/// and never restored to another device, or the Android Keystore.
class KeychainSecretStore implements SecretStore {
  const KeychainSecretStore();

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) => _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

enum LinkStatus { notJoined, joined, revoked }

/// The server's refusal of an enrolment code that is unknown, used or expired.
class JoinRefusedException implements Exception {
  @override
  String toString() => 'JoinRefusedException: the server refused the enrolment code';
}

typedef DeviceCredentials = ({Uri server, String token});

/// One language pack's membership of a backend: the server it joined and the
/// device token it holds there. Each pack joins, leaves and is revoked on its
/// own, so that one community's recordings never go to another's server.
class BackendLink {
  BackendLink._(this._secrets, String packId, this._server, this._token)
    : _serverKey = _serverKeyOf(packId),
      _tokenKey = _tokenKeyOf(packId),
      status = ValueNotifier(_statusOf(_server, _token));

  /// Opens the link [packId] keeps in [secrets], or one that is not joined
  /// when they cannot be read, as before the phone's first unlock.
  static Future<BackendLink> open(SecretStore secrets, {required String packId}) async {
    try {
      await _adoptUnkeyedJoin(secrets, packId);
      final server = await secrets.read(_serverKeyOf(packId));
      final token = await secrets.read(_tokenKeyOf(packId));
      return BackendLink._(secrets, packId, server == null ? null : Uri.parse(server), token);
    } on PlatformException {
      return BackendLink._(secrets, packId, null, null);
    }
  }

  /// Gives [packId] the join kept under no pack, unless it has a join of its
  /// own. Only a phone with a single pack holds such a join, so the first pack
  /// it opens is the one it joined under.
  static Future<void> _adoptUnkeyedJoin(SecretStore secrets, String packId) async {
    final server = await secrets.read(_unkeyedServerKey);
    if (server == null) return;
    if (await secrets.read(_serverKeyOf(packId)) == null) {
      final token = await secrets.read(_unkeyedTokenKey);
      await secrets.write(_serverKeyOf(packId), server);
      if (token != null) await secrets.write(_tokenKeyOf(packId), token);
    }
    await secrets.delete(_unkeyedTokenKey);
    await secrets.delete(_unkeyedServerKey);
  }

  final SecretStore _secrets;
  final String _serverKey;
  final String _tokenKey;
  Uri? _server;
  String? _token;

  final ValueNotifier<LinkStatus> status;

  /// The server joined or revoked from; null when not joined.
  Uri? get server => _server;

  /// Null unless joined.
  DeviceCredentials? get credentials {
    final server = _server;
    final token = _token;
    if (server == null || token == null) return null;
    return (server: server, token: token);
  }

  /// Redeems [code] for a device token and keeps it.
  ///
  /// Fails with [JoinRefusedException] when the server refuses the code, and
  /// with an [IOException] when it cannot be reached, answers otherwise or
  /// has not answered within [timeout].
  Future<void> join(JoinCode code, {HttpClient? client, Duration timeout = const Duration(seconds: 60)}) async {
    final http = client ?? (HttpClient()..connectionTimeout = connectTimeout);
    try {
      final String body;
      try {
        body = await _redeem(http, code).timeout(timeout);
      } on TimeoutException {
        throw const HttpException('No answer redeeming a code');
      }
      await _keep(code.server, _deviceToken(body));
    } finally {
      if (client == null) http.close(force: true);
    }
  }

  Future<String> _redeem(HttpClient http, JoinCode code) async {
    final request = await http.postUrl(_endpoint(code.server, '/v1/enrolments/redeem'));
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({'code': code.code}));
    final response = await request.close();
    final body = await utf8.decodeStream(response);
    if (response.statusCode == HttpStatus.unauthorized) throw JoinRefusedException();
    if (response.statusCode != HttpStatus.created) throw HttpException('HTTP ${response.statusCode} redeeming a code');
    return body;
  }

  /// Forgets the token after the server has refused it, keeping the server so
  /// the phone can say which one it was revoked from.
  Future<void> markRevoked() async {
    await _secrets.delete(_tokenKey);
    _token = null;
    status.value = _statusOf(_server, _token);
  }

  /// Revokes the token on the server and forgets the link either way.
  ///
  /// Returns whether the server confirmed it; when it was unreachable, the
  /// token stays valid there until the operator revokes it.
  Future<bool> leave({HttpClient? client}) async {
    final credentials = this.credentials;
    try {
      if (credentials == null) return true;
      return await _revoke(credentials, client);
    } finally {
      await _forget();
    }
  }

  Future<bool> _revoke(DeviceCredentials credentials, HttpClient? client) async {
    final http = client ?? HttpClient();
    try {
      final request = await http.deleteUrl(_endpoint(credentials.server, '/v1/device'));
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${credentials.token}');
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode == HttpStatus.noContent || response.statusCode == HttpStatus.unauthorized;
    } on IOException {
      return false;
    } finally {
      if (client == null) http.close();
    }
  }

  Future<void> _keep(Uri server, String token) async {
    await _secrets.write(_serverKey, server.toString());
    await _secrets.write(_tokenKey, token);
    _server = server;
    _token = token;
    status.value = _statusOf(_server, _token);
  }

  Future<void> _forget() async {
    await _secrets.delete(_tokenKey);
    await _secrets.delete(_serverKey);
    _server = null;
    _token = null;
    status.value = _statusOf(_server, _token);
  }
}

/// How long to wait for a connection to the server.
const connectTimeout = Duration(seconds: 20);

const _unkeyedServerKey = 'backend_server';
const _unkeyedTokenKey = 'backend_token';

String _serverKeyOf(String packId) => 'backend_server.$packId';
String _tokenKeyOf(String packId) => 'backend_token.$packId';

/// 256 random bits in unpadded base64url.
final _tokenPattern = RegExp(r'^rlpd_[A-Za-z0-9_-]{43}$');

LinkStatus _statusOf(Uri? server, String? token) => switch ((server, token)) {
  (null, _) => LinkStatus.notJoined,
  (_, null) => LinkStatus.revoked,
  _ => LinkStatus.joined,
};

/// [path] under [server], keeping any path the server is served under.
Uri _endpoint(Uri server, String path) => server.replace(path: '${server.path}$path');

String _deviceToken(String body) {
  final json = jsonDecode(body);
  final token = json is Map<String, dynamic> ? json['device_token'] : null;
  if (token is! String || !_tokenPattern.hasMatch(token)) throw const FormatException('Malformed device token');
  return token;
}
