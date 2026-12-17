import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/backend_link.dart';
import 'package:rlp_app/domain/join_code.dart';

import '../support/fake_backend.dart';
import '../support/fakes.dart';

void main() {
  const code = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  late FakeBackend backend;
  late MemorySecretStore secrets;

  setUp(() async {
    backend = await FakeBackend.start();
    backend.codes.add(code);
    secrets = MemorySecretStore();
  });

  tearDown(() => backend.stop());

  JoinCode joinCode() => JoinCode(server: backend.url, code: code);

  test('a phone that has never joined is not joined', () async {
    final link = await BackendLink.open(secrets, packId: 'karenni');
    expect(link.status.value, LinkStatus.notJoined);
    expect(link.credentials, isNull);
  });

  test('redeeming a code stores the server and the device token', () async {
    final link = await BackendLink.open(secrets, packId: 'karenni');
    await link.join(joinCode());

    final request = backend.requests.single;
    expect((request.method, request.path, request.authorisation), ('POST', '/v1/enrolments/redeem', null));
    expect(request.body, {'code': code});
    expect(link.status.value, LinkStatus.joined);
    expect(link.credentials!.server, backend.url);
    expect(backend.tokens, {link.credentials!.token});

    final reopened = await BackendLink.open(secrets, packId: 'karenni');
    expect(reopened.status.value, LinkStatus.joined);
    expect(reopened.credentials!.token, link.credentials!.token);
  });

  test('a refused code stores nothing', () async {
    backend.codes.clear();
    final link = await BackendLink.open(secrets, packId: 'karenni');
    await expectLater(link.join(joinCode()), throwsA(isA<JoinRefusedException>()));
    expect(link.status.value, LinkStatus.notJoined);
    expect(secrets.values, isEmpty);
  });

  test('an unreachable server stores nothing', () async {
    await backend.stop();
    final link = await BackendLink.open(secrets, packId: 'karenni');
    await expectLater(link.join(joinCode()), throwsA(isA<IOException>()));
    expect(link.status.value, LinkStatus.notJoined);
    expect(secrets.values, isEmpty);
  });

  test('a server that never answers is a network failure and stores nothing', () async {
    backend.silent = true;
    final link = await BackendLink.open(secrets, packId: 'karenni');
    await expectLater(link.join(joinCode(), timeout: const Duration(milliseconds: 200)), throwsA(isA<IOException>()));
    expect(link.status.value, LinkStatus.notJoined);
    expect(secrets.values, isEmpty);
  }, timeout: const Timeout(Duration(seconds: 5)));

  test('a server error stores nothing', () async {
    backend.reply(500, body: {'error': 'internal', 'message': 'Refused.'});
    final link = await BackendLink.open(secrets, packId: 'karenni');
    await expectLater(link.join(joinCode()), throwsA(isA<HttpException>()));
    expect(secrets.values, isEmpty);
  });

  test('a malformed device token stores nothing', () async {
    backend.reply(201, body: {'device_token': 'not-a-token'});
    final link = await BackendLink.open(secrets, packId: 'karenni');
    await expectLater(link.join(joinCode()), throwsFormatException);
    expect(secrets.values, isEmpty);
  });

  test('a revoked token is forgotten and the server remembered', () async {
    final link = await BackendLink.open(secrets, packId: 'karenni');
    await link.join(joinCode());
    await link.markRevoked();

    expect(link.status.value, LinkStatus.revoked);
    expect(link.credentials, isNull);
    expect(link.server, backend.url);
    expect((await BackendLink.open(secrets, packId: 'karenni')).status.value, LinkStatus.revoked);
    expect(secrets.values.values, isNot(contains(startsWith('rlpd_'))));
  });

  test('leaving revokes the token on the server and forgets the link', () async {
    final link = await BackendLink.open(secrets, packId: 'karenni');
    await link.join(joinCode());
    final token = link.credentials!.token;

    expect(await link.leave(), isTrue);
    final request = backend.requests.last;
    expect((request.method, request.path, request.authorisation), ('DELETE', '/v1/device', 'Bearer $token'));
    expect(backend.tokens, isEmpty);
    expect(link.status.value, LinkStatus.notJoined);
    expect(secrets.values, isEmpty);
  });

  test('leaving with a token the server already revoked still forgets the link', () async {
    final link = await BackendLink.open(secrets, packId: 'karenni');
    await link.join(joinCode());
    backend.tokens.clear();

    expect(await link.leave(), isTrue);
    expect(secrets.values, isEmpty);
  });

  test('leaving an unreachable server forgets the link and says the server was not told', () async {
    final link = await BackendLink.open(secrets, packId: 'karenni');
    await link.join(joinCode());
    await backend.stop();

    expect(await link.leave(), isFalse);
    expect(link.status.value, LinkStatus.notJoined);
    expect(secrets.values, isEmpty);
  });

  test('leaving after a revocation forgets the server without asking it', () async {
    final link = await BackendLink.open(secrets, packId: 'karenni');
    await link.join(joinCode());
    await link.markRevoked();
    final asked = backend.requests.length;

    expect(await link.leave(), isTrue);
    expect(backend.requests, hasLength(asked));
    expect(link.status.value, LinkStatus.notJoined);
    expect(secrets.values, isEmpty);
  });

  group('per language pack', () {
    const other = 'ZYXWVUTSRQPONMLKJIHGFEDCBA';

    setUp(() => backend.codes.add(other));

    test('a join belongs to the pack it was made under', () async {
      final karenni = await BackendLink.open(secrets, packId: 'karenni');
      await karenni.join(joinCode());

      final second = await BackendLink.open(secrets, packId: 'second');
      expect(second.status.value, LinkStatus.notJoined);
      expect(second.credentials, isNull);
      expect(second.server, isNull);

      final reopened = await BackendLink.open(secrets, packId: 'karenni');
      expect(reopened.credentials!.token, karenni.credentials!.token);
    });

    test('leaving one pack leaves another pack\'s join alone', () async {
      final karenni = await BackendLink.open(secrets, packId: 'karenni');
      await karenni.join(joinCode());
      final second = await BackendLink.open(secrets, packId: 'second');
      await second.join(JoinCode(server: backend.url, code: other));

      expect(await second.leave(), isTrue);

      final reopened = await BackendLink.open(secrets, packId: 'karenni');
      expect(reopened.status.value, LinkStatus.joined);
      expect(reopened.credentials!.token, karenni.credentials!.token);
      expect(backend.tokens, {karenni.credentials!.token});
    });

    test('a revocation under one pack leaves another pack joined', () async {
      final karenni = await BackendLink.open(secrets, packId: 'karenni');
      await karenni.join(joinCode());
      final second = await BackendLink.open(secrets, packId: 'second');
      await second.join(JoinCode(server: backend.url, code: other));

      await second.markRevoked();

      expect((await BackendLink.open(secrets, packId: 'karenni')).status.value, LinkStatus.joined);
      expect((await BackendLink.open(secrets, packId: 'second')).status.value, LinkStatus.revoked);
    });

    test('a join kept before joins were per pack moves to the first pack opened', () async {
      final token = 'rlpd_${'a' * 43}';
      secrets.values.addAll({'backend_server': backend.url.toString(), 'backend_token': token});

      final karenni = await BackendLink.open(secrets, packId: 'karenni');

      expect(karenni.status.value, LinkStatus.joined);
      expect(karenni.credentials, (server: backend.url, token: token));
      expect(secrets.values.keys, isNot(contains('backend_server')));
      expect(secrets.values.keys, isNot(contains('backend_token')));
      expect((await BackendLink.open(secrets, packId: 'second')).status.value, LinkStatus.notJoined);
      expect((await BackendLink.open(secrets, packId: 'karenni')).credentials!.token, token);
    });

    test('a join kept before joins were per pack never replaces the pack\'s own', () async {
      final karenni = await BackendLink.open(secrets, packId: 'karenni');
      await karenni.join(joinCode());
      secrets.values['backend_server'] = 'https://elsewhere.example';

      final reopened = await BackendLink.open(secrets, packId: 'karenni');

      expect(reopened.credentials, karenni.credentials);
      expect(secrets.values.keys, isNot(contains('backend_server')));
    });

    test('a move interrupted by the keychain finishes the next time the pack opens', () async {
      final token = 'rlpd_${'a' * 43}';
      final failing = FailingDeleteSecretStore()
        ..values.addAll({'backend_server': backend.url.toString(), 'backend_token': token});

      expect((await BackendLink.open(failing, packId: 'karenni')).status.value, LinkStatus.notJoined);
      expect(failing.values['backend_server'], backend.url.toString());

      failing.failDeletes = false;
      final reopened = await BackendLink.open(failing, packId: 'karenni');

      expect(reopened.credentials, (server: backend.url, token: token));
      expect(failing.values.keys, isNot(contains('backend_server')));
      expect(failing.values.keys, isNot(contains('backend_token')));
    });

    test('a revocation kept before joins were per pack moves too', () async {
      secrets.values['backend_server'] = backend.url.toString();

      final karenni = await BackendLink.open(secrets, packId: 'karenni');

      expect(karenni.status.value, LinkStatus.revoked);
      expect(karenni.server, backend.url);
      expect(secrets.values.keys, isNot(contains('backend_server')));
    });
  });
}
