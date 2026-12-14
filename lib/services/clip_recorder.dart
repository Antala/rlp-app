import 'dart:io';

import 'package:record/record.dart';

import '../domain/recording.dart';

/// Records the microphone as 16 kHz mono 16-bit PCM WAV, the format the
/// speech models and the export expect.
class ClipRecorder {
  final _recorder = AudioRecorder();
  String? _path;

  /// Asks for the microphone if needed; false when it was refused.
  Future<bool> requestPermission() => _recorder.hasPermission();

  Future<void> start(String path) async {
    _path = path;
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.wav, sampleRate: recordingSampleRate, numChannels: 1),
      path: path,
    );
  }

  /// Stops and returns the file path, or null if nothing was recording.
  Future<String?> stop() async {
    _path = null;
    return _recorder.stop();
  }

  /// Stops recording and deletes the clip.
  Future<void> cancel() async {
    final path = _path;
    _path = null;
    await _recorder.cancel();
    // The plugin deletes the file too, but a clip left behind would hold a voice nobody agreed to keep.
    if (path != null && await File(path).exists()) {
      await File(path).delete();
    }
  }

  Future<void> dispose() => _recorder.dispose();
}
