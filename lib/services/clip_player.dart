import 'package:just_audio/just_audio.dart';

/// Plays one clip at a time.
class ClipPlayer {
  final _player = AudioPlayer();

  /// The path being played, or null when idle.
  String? get playingPath => _player.playing ? _path : null;
  String? _path;

  Stream<bool> get playingChanges => _player.playingStream;

  /// Plays [path] from the start; completes when it finishes or is stopped.
  Future<void> play(String path) => _playFrom(path, () => _player.setFilePath(path));

  /// Plays the bundled [asset] from the start; completes when it finishes or is stopped.
  Future<void> playAsset(String asset) => _playFrom(asset, () => _player.setAsset(asset));

  Future<void> _playFrom(String path, Future<void> Function() load) async {
    await _player.stop();
    _path = path;
    await load();
    await _player.play();
    await _player.stop();
  }

  Future<void> stop() => _player.stop();

  Future<void> dispose() => _player.dispose();
}
