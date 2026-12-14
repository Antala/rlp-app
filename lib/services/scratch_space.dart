import 'dart:io';

import 'package:uuid/uuid.dart';

import '../domain/calendar_date.dart';

/// The app's temporary files: clips not yet saved, export zips and the
/// copies the share sheet makes of them, all of which may hold voices.
class ScratchSpace {
  ScratchSpace._(this.temporary);

  /// Opens scratch space in the app's [temporary] folder, deleting whatever
  /// an earlier run left there.
  static Future<ScratchSpace> open(Directory temporary) async {
    final space = ScratchSpace._(temporary);
    await _empty(space.clips);
    await space.deleteExports();
    await space.clips.create(recursive: true);
    await space._exports.create(recursive: true);
    return space;
  }

  final Directory temporary;

  /// Holds clips until they are saved or discarded.
  Directory get clips => Directory('${temporary.path}/clips');

  Directory get _exports => Directory('${temporary.path}/exports');

  /// Where share_plus copies a shared file on Android, as the app's temporary folder is its cache.
  Directory get _shareCopies => Directory('${temporary.path}/share_plus');

  /// A fresh path for a new clip.
  String newClipPath() => '${clips.path}/${const Uuid().v4()}.wav';

  /// Where an export of [packId] made [on] is written.
  File exportFile(String packId, CalendarDate on) => File('${_exports.path}/$packId-$on.zip');

  /// Deletes every export zip, and every copy the share sheet made of one.
  Future<void> deleteExports() async {
    await _empty(_exports);
    await _empty(_shareCopies);
  }

  Future<void> delete(File file) async {
    if (await file.exists()) {
      await file.delete();
    }
  }
}

Future<void> _empty(Directory directory) async {
  if (!await directory.exists()) return;
  await for (final entry in directory.list()) {
    await entry.delete(recursive: true);
  }
}
