import 'dart:math';

import 'package:flutter/foundation.dart';

final _speakerIdPattern = RegExp(r'^spk-[0-9a-f]{6}$');

/// Issues speaker ids from random bytes alone, never from anything about the
/// person, since in a small community a derived id could be reversed.
class SpeakerIdGenerator {
  SpeakerIdGenerator([Random? random]) : random = random ?? Random.secure();

  @visibleForTesting
  final Random random;

  /// Returns a new `spk-` id that is not in [taken].
  String next({Set<String> taken = const {}}) {
    while (true) {
      final hex = List.generate(3, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      final id = 'spk-$hex';
      if (!taken.contains(id)) {
        return id;
      }
    }
  }
}

/// Normalises a typed speaker id, or returns null when it is not one.
///
/// Accepts the six hex digits alone, in either case.
String? parseSpeakerId(String typed) {
  var id = typed.trim().toLowerCase();
  if (!id.startsWith('spk-')) {
    id = 'spk-$id';
  }
  return _speakerIdPattern.hasMatch(id) ? id : null;
}
