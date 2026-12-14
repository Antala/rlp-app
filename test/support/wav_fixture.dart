import 'dart:typed_data';

/// Builds a minimal mono 16-bit PCM WAV file around [samples].
Uint8List encodeWav(Int16List samples, {required int sampleRate}) {
  final dataSize = samples.lengthInBytes;
  final header = ByteData(44)
    ..setUint32(0, 0x52494646) // RIFF
    ..setUint32(4, 36 + dataSize, Endian.little)
    ..setUint32(8, 0x57415645) // WAVE
    ..setUint32(12, 0x666d7420) // fmt
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, sampleRate, Endian.little)
    ..setUint32(28, sampleRate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(36, 0x64617461) // data
    ..setUint32(40, dataSize, Endian.little);
  return (BytesBuilder()
        ..add(header.buffer.asUint8List())
        ..add(samples.buffer.asUint8List()))
      .toBytes();
}

/// One second of silence at 16 kHz.
Uint8List silentWav({double seconds = 1}) => encodeWav(Int16List((16000 * seconds).round()), sampleRate: 16000);
