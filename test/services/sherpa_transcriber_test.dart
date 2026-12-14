@Tags(['model'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/services/transcriber.dart';

/// Runs only when RLP_ASR_MODEL_DIR names an unpacked sherpa-onnx Omnilingual
/// model, as the model is far too large to keep in the repository.
void main() {
  final modelDirectory = Platform.environment['RLP_ASR_MODEL_DIR'];

  test(
    'transcribes the model\'s own English test clip',
    () async {
      final transcriber = SherpaOmnilingualTranscriber(
        modelPath: '$modelDirectory/model.int8.onnx',
        tokensPath: '$modelDirectory/tokens.txt',
        nativeLibraryPath: _macosLibraryRoot(),
      );
      final text = await transcriber.transcribe('$modelDirectory/test_wavs/en.wav');
      expect(text.trim(), isNotEmpty);
      // ignore: avoid_print
      print('Transcribed: $text');
    },
    skip: modelDirectory == null ? 'Set RLP_ASR_MODEL_DIR to run' : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

/// The sherpa_onnx_macos package folder, since a host test has no app binary
/// for the native library to be linked into.
String _macosLibraryRoot() {
  final config = jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map<String, dynamic>;
  final package = (config['packages'] as List).cast<Map<String, dynamic>>().firstWhere(
    (package) => package['name'] == 'sherpa_onnx_macos',
  );
  return Uri.parse('${package['rootUri']}/').resolve('macos').toFilePath();
}
