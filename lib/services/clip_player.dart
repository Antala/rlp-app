import 'package:just_audio/just_audio.dart';

/// Plays one clip at a time.
class ClipPlayer {
  final _player = AudioPlayer();

  /// The path being played, or null when idle.
  String? get playingPath => _player.playing ? _path : null;
  String? _path;

  Stream<bool> get playingChanges => _player.playingStream;

  /// Plays [path] from the start; completes when it finishes or is stopped.
  Future<void> play(String path) async {
    await _player.stop();
    _path = path;
    await _player.setFilePath(path);
    await _player.play();
    await _player.stop();
  }

  Future<void> stop() => _player.stop();

  Future<void> dispose() => _player.dispose();
}
