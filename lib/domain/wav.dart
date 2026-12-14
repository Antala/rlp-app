import 'dart:typed_data';

/// The format of a PCM WAV file, read from its header.
class WavInfo {
  const WavInfo({
    required this.sampleRate,
    required this.channels,
    required this.bitsPerSample,
    required this.dataBytes,
  });

  /// Reads the `fmt ` and `data` chunks, skipping any others.
  factory WavInfo.parse(Uint8List bytes) {
    if (bytes.length < 12 || _tag(bytes, 0) != 'RIFF' || _tag(bytes, 8) != 'WAVE') {
      throw const FormatException('Not a WAV file');
    }
    final view = ByteData.sublistView(bytes);
    int? sampleRate;
    int? channels;
    int? bitsPerSample;
    var offset = 12;
    while (offset + 8 <= bytes.length) {
      final tag = _tag(bytes, offset);
      final size = view.getUint32(offset + 4, Endian.little);
      final body = offset + 8;
      if (tag == 'fmt ') {
        channels = view.getUint16(body + 2, Endian.little);
        sampleRate = view.getUint32(body + 4, Endian.little);
        bitsPerSample = view.getUint16(body + 14, Endian.little);
      }
      if (tag == 'data') {
        if (sampleRate == null) {
          throw const FormatException('WAV data before its format');
        }
        // A recorder stopped mid-write can leave a size past the end of the file.
        final dataBytes = size.clamp(0, bytes.length - body);
        return WavInfo(
          sampleRate: sampleRate,
          channels: channels!,
          bitsPerSample: bitsPerSample!,
          dataBytes: dataBytes,
        );
      }
      offset = body + size + size % 2;
    }
    throw const FormatException('WAV file has no data chunk');
  }

  final int sampleRate;
  final int channels;
  final int bitsPerSample;
  final int dataBytes;

  double get durationSeconds => dataBytes / (sampleRate * channels * bitsPerSample ~/ 8);
}

String _tag(Uint8List bytes, int offset) => String.fromCharCodes(bytes.sublist(offset, offset + 4));
