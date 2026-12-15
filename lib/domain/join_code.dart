import 'dart:convert';

import 'package:flutter/foundation.dart';

/// The server and single-use enrolment code a phone joins with, read from the
/// text of the QR code the dashboard shows.
@immutable
class JoinCode {
  const JoinCode({required this.server, required this.code});

  /// Reads `{"rlp":1,"url":"https://…","code":"…"}`, failing with a
  /// [FormatException] on any other shape or version.
  ///
  /// [allowLocalServer] also accepts plain http to `localhost` and
  /// `127.0.0.1`, for development builds.
  factory JoinCode.parse(String text, {bool allowLocalServer = false}) {
    final json = jsonDecode(text.trim());
    if (json is! Map<String, dynamic>) throw const FormatException('Not a join code');
    if (json['rlp'] != 1) throw const FormatException('Not a version 1 join code');
    final code = json['code'];
    if (code is! String || !_code.hasMatch(code)) throw const FormatException('Malformed enrolment code');
    final url = json['url'];
    if (url is! String) throw const FormatException('No server URL');
    return JoinCode(
      server: _parseServer(url, allowLocalServer: allowLocalServer),
      code: code,
    );
  }

  /// The server's base URL, without a trailing slash.
  final Uri server;
  final String code;

  @override
  bool operator ==(Object other) => other is JoinCode && other.server == server && other.code == code;

  @override
  int get hashCode => Object.hash(server, code);
}

/// 128 bits in RFC 4648 base32, unpadded.
final _code = RegExp(r'^[A-Z2-7]{26}$');

Uri _parseServer(String url, {required bool allowLocalServer}) {
  final uri = Uri.parse(url);
  if (uri.host.isEmpty || uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) {
    throw const FormatException('Malformed server URL');
  }
  final local = uri.scheme == 'http' && (uri.host == 'localhost' || uri.host == '127.0.0.1');
  if (uri.scheme != 'https' && !(allowLocalServer && local)) {
    throw const FormatException('The server URL must use https');
  }
  final path = uri.path.endsWith('/') ? uri.path.substring(0, uri.path.length - 1) : uri.path;
  return uri.replace(path: path);
}
