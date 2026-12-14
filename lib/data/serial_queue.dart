import 'dart:async';

/// Runs asynchronous tasks one at a time, in the order they were added.
class SerialQueue {
  Future<void> _last = Future.value();

  /// Runs [task] once every task added before it has finished, and completes with its result.
  Future<T> run<T>(Future<T> Function() task) {
    final result = _last.then((_) => task());
    _last = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
}
