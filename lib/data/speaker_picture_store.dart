import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../domain/speaker_picture.dart';
import 'serial_queue.dart';

/// The picture kept for each speaker, chosen or shown, by speaker id. Kept on
/// this phone only: it is never exported, uploaded or snapshotted.
class SpeakerPictureStore {
  SpeakerPictureStore._(this._file, this._chosen);

  /// Opens the choices kept in [file], deleting those of anyone not in [speakers]
  /// and any it cannot read.
  static Future<SpeakerPictureStore> open(File file, {required Set<String> speakers}) async {
    final stored = await _read(file);
    final chosen = <String, PictureChoice>{
      for (final MapEntry(:key, :value) in (stored ?? const {}).entries)
        if (speakers.contains(key) && value is Map<String, dynamic>) key: ?choiceFromJson(value),
    };
    final pictures = SpeakerPictureStore._(file, chosen);
    if (stored == null || chosen.length != stored.length) {
      try {
        await pictures._save();
      } on FileSystemException {
        // The next change saves the file.
      }
    }
    return pictures;
  }

  /// Null when [file] cannot be read or holds no JSON object.
  static Future<Map<String, dynamic>?> _read(File file) async {
    try {
      if (!await file.exists()) return const {};
      return switch (jsonDecode(utf8.decode(await file.readAsBytes()))) {
        final Map<String, dynamic> object => object,
        _ => null,
      };
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  final File _file;
  final Map<String, PictureChoice> _chosen;
  final _writes = SerialQueue();

  /// Counts the changes made since opening.
  final revision = ValueNotifier(0);

  Map<String, PictureChoice> get chosen => Map.unmodifiable(_chosen);

  Future<void> choose(String speakerId, PictureChoice choice) => _change(() => _chosen[speakerId] = choice);

  /// Keeps every choice in [choices], in one write.
  Future<void> chooseAll(Map<String, PictureChoice> choices) => _change(() => _chosen.addAll(choices));

  Future<void> forget(String speakerId) => _change(() => _chosen.remove(speakerId));

  Future<void> _change(void Function() edit) => _writes.run(() async {
    edit();
    await _save();
    revision.value++;
  });

  /// Replaces the file whole, through a temporary file, so a crash never leaves half of it.
  Future<void> _save() async {
    final temporary = File('${_file.path}.${const Uuid().v4()}.tmp');
    try {
      await temporary.writeAsString(
        jsonEncode({for (final MapEntry(:key, :value) in _chosen.entries) key: choiceToJson(value)}),
        flush: true,
      );
      await temporary.rename(_file.path);
    } catch (_) {
      try {
        await temporary.delete();
      } on FileSystemException {
        // Leave it for the next start-up to remove, so that the error rethrown is the one that matters.
      }
      rethrow;
    }
  }
}
