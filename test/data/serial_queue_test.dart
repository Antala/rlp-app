import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/serial_queue.dart';

void main() {
  test('runs each task only after the one before it has finished', () async {
    final queue = SerialQueue();
    final first = Completer<void>();
    final order = <String>[];

    final firstDone = queue.run(() async {
      await first.future;
      order.add('first');
    });
    final secondDone = queue.run(() async => order.add('second'));
    await Future<void>.delayed(Duration.zero);
    expect(order, isEmpty);

    first.complete();
    await Future.wait([firstDone, secondDone]);
    expect(order, ['first', 'second']);
  });

  test('carries on after a task fails, passing the failure to its caller', () async {
    final queue = SerialQueue();
    final failed = queue.run<void>(() async => throw StateError('broken'));
    final next = queue.run(() async => 'ran');

    await expectLater(failed, throwsStateError);
    expect(await next, 'ran');
  });
}
