import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/wav.dart';

import '../support/wav_fixture.dart';

void main() {
  test('reads the format and duration of a 16 kHz mono 16-bit WAV', () {
    final bytes = encodeWav(Int16List(16000 * 3 ~/ 2), sampleRate: 16000);
    final info = WavInfo.parse(bytes);

    expect(info.sampleRate, 16000);
    expect(info.channels, 1);
    expect(info.bitsPerSample, 16);
    expect(info.durationSeconds, closeTo(1.5, 1e-9));
  });

  test('skips chunks before the data chunk', () {
    final plain = encodeWav(Int16List(1600), sampleRate: 16000);
    final withList = BytesBuilder()
      ..add(plain.sublist(0, 36))
      ..add('LIST'.codeUnits)
      ..add([4, 0, 0, 0])
      ..add('INFO'.codeUnits)
      ..add(plain.sublist(36));
    expect(WavInfo.parse(withList.toBytes()).durationSeconds, closeTo(0.1, 1e-9));
  });

  test('rejects bytes that are not WAV', () {
    expect(() => WavInfo.parse(Uint8List(10)), throwsFormatException);
    expect(() => WavInfo.parse(Uint8List.fromList('RIFF0000WAVEjunk'.codeUnits)), throwsFormatException);
  });
}
