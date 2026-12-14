import 'dart:isolate';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;

/// Turns a recorded WAV into draft text for a person to correct.
abstract interface class Transcriber {
  Future<String> transcribe(String wavPath);
}

/// Runs a sherpa-onnx Omnilingual CTC model on the device.
class SherpaOmnilingualTranscriber implements Transcriber {
  const SherpaOmnilingualTranscriber({
    required this.modelPath,
    required this.tokensPath,
    this.threads = 2,
    this.nativeLibraryPath,
  });

  final String modelPath;
  final String tokensPath;
  final int threads;

  /// Where sherpa-onnx's native library lives, or null to use the one linked
  /// into the app. Only a host test outside the app needs to set it.
  final String? nativeLibraryPath;

  /// Decodes in a background isolate, as loading the model takes seconds.
  @override
  Future<String> transcribe(String wavPath) {
    final modelPath = this.modelPath;
    final tokensPath = this.tokensPath;
    final threads = this.threads;
    final nativeLibraryPath = this.nativeLibraryPath;
    return Isolate.run(() {
      sherpa_onnx.initBindings(nativeLibraryPath);
      return _decode(modelPath, tokensPath, threads, wavPath);
    });
  }
}

String _decode(String modelPath, String tokensPath, int threads, String wavPath) {
  final recognizer = sherpa_onnx.OfflineRecognizer(
    sherpa_onnx.OfflineRecognizerConfig(
      model: sherpa_onnx.OfflineModelConfig(
        omnilingual: sherpa_onnx.OfflineOmnilingualAsrCtcModelConfig(model: modelPath),
        tokens: tokensPath,
        numThreads: threads,
        debug: false,
      ),
    ),
  );
  final stream = recognizer.createStream();
  try {
    final wave = sherpa_onnx.readWave(wavPath);
    stream.acceptWaveform(samples: wave.samples, sampleRate: wave.sampleRate);
    recognizer.decode(stream);
    return recognizer.getResult(stream).text.trim();
  } finally {
    stream.free();
    recognizer.free();
  }
}
