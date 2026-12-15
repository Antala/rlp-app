import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:rlp_app/data/backend_link.dart';
import 'package:rlp_app/services/clip_recorder.dart';
import 'package:rlp_app/services/file_sharer.dart';

import 'wav_fixture.dart';

/// Records a second and a half of silence instead of using the microphone,
/// creating the file on start as the real recorder does.
class SilentRecorder implements ClipRecorder {
  /// When set, starting waits for it, as a real microphone takes time to open.
  Completer<void>? startGate;
  String? _path;

  bool get isRecording => _path != null;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> start(String path) async {
    await startGate?.future;
    File(path).writeAsBytesSync(silentWav(seconds: 0));
    _path = path;
  }

  @override
  Future<String?> stop() async {
    final path = _path;
    if (path == null) return null;
    File(path).writeAsBytesSync(silentWav(seconds: 1.5));
    _path = null;
    return path;
  }

  @override
  Future<void> cancel() async {
    final path = _path;
    _path = null;
    if (path != null && File(path).existsSync()) {
      File(path).deleteSync();
    }
  }

  @override
  Future<void> dispose() async {}
}

/// Copies each shared file into `share_plus/` beside the scratch folders, as
/// share_plus does on Android, and remembers what it was given.
class CopyingSharer implements FileSharer {
  CopyingSharer(this.temporary);

  final Directory temporary;
  final shared = <String>[];

  @override
  Future<void> share(File file, {required String mimeType, Rect? origin}) async {
    shared.add(file.path);
    final copies = Directory('${temporary.path}/share_plus')..createSync(recursive: true);
    file.copySync('${copies.path}/${file.uri.pathSegments.last}');
  }
}

/// Keeps secrets in memory instead of the Keychain or Keystore.
class MemorySecretStore implements SecretStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}
