import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/join_code.dart';

void main() {
  const code = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';

  String text(Map<String, Object?> json) => jsonEncode(json);

  test('reads the server and code from the QR text', () {
    final join = JoinCode.parse(text({'rlp': 1, 'url': 'https://rlp.example', 'code': code}));
    expect(join.server, Uri.parse('https://rlp.example'));
    expect(join.code, code);
  });

  test('accepts the text with surrounding whitespace, as a paste carries', () {
    final join = JoinCode.parse('  ${text({'rlp': 1, 'url': 'https://rlp.example/', 'code': code})}\n');
    expect(join.server, Uri.parse('https://rlp.example'));
  });

  test('keeps a path the server is served under, without its trailing slash', () {
    final join = JoinCode.parse(text({'rlp': 1, 'url': 'https://example.org/rlp/', 'code': code}));
    expect(join.server, Uri.parse('https://example.org/rlp'));
  });

  test('accepts http on localhost only when local servers are allowed', () {
    for (final url in ['http://localhost:8080', 'http://127.0.0.1:8080']) {
      final json = text({'rlp': 1, 'url': url, 'code': code});
      expect(JoinCode.parse(json, allowLocalServer: true).server, Uri.parse(url));
      expect(() => JoinCode.parse(json), throwsFormatException, reason: url);
    }
  });

  final refused = <String, String>{
    'not JSON': 'rlp.example $code',
    'a JSON list': '[1]',
    'a later version': text({'rlp': 2, 'url': 'https://rlp.example', 'code': code}),
    'no version': text({'url': 'https://rlp.example', 'code': code}),
    'a version as text': text({'rlp': '1', 'url': 'https://rlp.example', 'code': code}),
    'no url': text({'rlp': 1, 'code': code}),
    'http to another host': text({'rlp': 1, 'url': 'http://rlp.example', 'code': code}),
    'http to a lookalike of localhost': text({'rlp': 1, 'url': 'http://localhost.example', 'code': code}),
    'another scheme': text({'rlp': 1, 'url': 'ftp://rlp.example', 'code': code}),
    'no host': text({'rlp': 1, 'url': 'https://', 'code': code}),
    'a user in the url': text({'rlp': 1, 'url': 'https://someone@rlp.example', 'code': code}),
    'a query': text({'rlp': 1, 'url': 'https://rlp.example?x=1', 'code': code}),
    'a fragment': text({'rlp': 1, 'url': 'https://rlp.example#x', 'code': code}),
    'no code': text({'rlp': 1, 'url': 'https://rlp.example'}),
    'a short code': text({'rlp': 1, 'url': 'https://rlp.example', 'code': code.substring(1)}),
    'a long code': text({'rlp': 1, 'url': 'https://rlp.example', 'code': '${code}A'}),
    'a code outside base32': text({'rlp': 1, 'url': 'https://rlp.example', 'code': '${code.substring(1)}1'}),
    'a lowercase code': text({'rlp': 1, 'url': 'https://rlp.example', 'code': code.toLowerCase()}),
    'a code as a number': text({'rlp': 1, 'url': 'https://rlp.example', 'code': 12}),
  };
  for (final MapEntry(key: reason, value: source) in refused.entries) {
    test('refuses $reason', () {
      expect(() => JoinCode.parse(source, allowLocalServer: true), throwsFormatException);
    });
  }
}
