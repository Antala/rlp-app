import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/speaker_id.dart';

/// Returns the queued values in order, so an id can be predicted.
class QueuedRandom implements Random {
  QueuedRandom(this.values);

  final List<int> values;
  var _next = 0;

  @override
  int nextInt(int max) => values[_next++] % max;

  @override
  bool nextBool() => throw UnimplementedError();

  @override
  double nextDouble() => throw UnimplementedError();
}

void main() {
  test('is spk- followed by six lowercase hex digits', () {
    final id = SpeakerIdGenerator().next();
    expect(RegExp(r'^spk-[0-9a-f]{6}$').hasMatch(id), isTrue, reason: id);
  });

  test('is built only from the random source', () {
    final generator = SpeakerIdGenerator(QueuedRandom([0x0a, 0xbc, 0x01]));
    expect(generator.next(), 'spk-0abc01');
  });

  test('defaults to the secure random source', () {
    expect(SpeakerIdGenerator().random.runtimeType, Random.secure().runtimeType);
  });

  test('skips ids already taken', () {
    final generator = SpeakerIdGenerator(QueuedRandom([1, 2, 3, 4, 5, 6]));
    expect(generator.next(taken: {'spk-010203'}), 'spk-040506');
  });

  test('gives distinct ids across many draws', () {
    final generator = SpeakerIdGenerator();
    final ids = <String>{};
    for (var i = 0; i < 200; i++) {
      ids.add(generator.next(taken: ids));
    }
    expect(ids.length, 200);
  });

  test('recognises valid ids and normalises typed ones', () {
    expect(parseSpeakerId('spk-0abc01'), 'spk-0abc01');
    expect(parseSpeakerId('  SPK-0ABC01 '), 'spk-0abc01');
    expect(parseSpeakerId('0abc01'), 'spk-0abc01');
    expect(parseSpeakerId('spk-0abc0'), isNull);
    expect(parseSpeakerId('Mary'), isNull);
  });
}
