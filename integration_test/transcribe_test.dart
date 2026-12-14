import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rlp_app/services/transcriber.dart';

/// Checks that sherpa-onnx loads and runs inside the app on a simulator or
/// device. Pass the unpacked model folder, readable by the app, with
/// `--dart-define=RLP_ASR_MODEL_DIR=<folder>`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const modelDirectory = String.fromEnvironment('RLP_ASR_MODEL_DIR');

  testWidgets(
    'transcribes the model\'s own English test clip',
    (tester) async {
      const transcriber = SherpaOmnilingualTranscriber(
        modelPath: '$modelDirectory/model.int8.onnx',
        tokensPath: '$modelDirectory/tokens.txt',
      );
      final text = await tester.runAsync(() => transcriber.transcribe('$modelDirectory/test_wavs/en.wav'));
      // ignore: avoid_print
      print('Transcribed: $text');
      expect(text, contains('country'));
    },
    skip: modelDirectory.isEmpty,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
