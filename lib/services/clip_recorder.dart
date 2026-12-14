import 'package:record/record.dart';

import '../domain/recording.dart';

/// Records the microphone as 16 kHz mono 16-bit PCM WAV, the format the
/// speech models and the export expect.
class ClipRecorder {
  final _recorder = AudioRecorder();

  /// Asks for the microphone if needed; false when it was refused.
  Future<bool> requestPermission() => _recorder.hasPermission();

  Future<void> start(String path) => _recorder.start(
    const RecordConfig(encoder: AudioEncoder.wav, sampleRate: recordingSampleRate, numChannels: 1),
    path: path,
  );

  /// Stops and returns the file path, or null if nothing was recording.
  Future<String?> stop() => _recorder.stop();

  Future<void> dispose() => _recorder.dispose();
}
