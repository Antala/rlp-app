import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../domain/speaker_picture.dart';
import 'serial_queue.dart';

/// The pictures speakers chose, by speaker id. Kept on this phone only: it
/// is never exported, uploaded or snapshotted.
class SpeakerPictureStore {
  SpeakerPictureStore._(this._file, this._chosen);

  /// Opens the choices kept in [file], deleting those of anyone not in [speakers].
  static Future<SpeakerPictureStore> open(File file, {required Set<String> speakers}) async {
    final stored = await file.exists() ? jsonDecode(await file.readAsString()) as Map<String, dynamic> : const {};
    final chosen = <String, PictureChoice>{
      for (final MapEntry(:key, :value) in stored.entries)
        if (speakers.contains(key))
          if (choiceFromJson(value as Map<String, dynamic>) case final choice?) key: choice,
    };
    final pictures = SpeakerPictureStore._(file, chosen);
    if (chosen.length != stored.length) await pictures._save();
    return pictures;
  }

  final File _file;
  final Map<String, PictureChoice> _chosen;
  final _writes = SerialQueue();

  /// Counts the changes made since opening.
  final revision = ValueNotifier(0);

  Map<String, PictureChoice> get chosen => Map.unmodifiable(_chosen);

  Future<void> choose(String speakerId, PictureChoice choice) => _change(() => _chosen[speakerId] = choice);

  Future<void> forget(String speakerId) => _change(() => _chosen.remove(speakerId));

  Future<void> _change(void Function() edit) => _writes.run(() async {
    edit();
    await _save();
    revision.value++;
  });

  /// Replaces the file whole, through a temporary file, so a crash never leaves half of it.
  Future<void> _save() async {
    final temporary = File('${_file.path}.${const Uuid().v4()}.tmp');
    await temporary.writeAsString(
      jsonEncode({for (final MapEntry(:key, :value) in _chosen.entries) key: choiceToJson(value)}),
      flush: true,
    );
    await temporary.rename(_file.path);
  }
}
