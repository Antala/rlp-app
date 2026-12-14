import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../domain/recording.dart';
import '../services/clip_recorder.dart';
import 'common.dart';

/// A record button that captures one clip of at most [maxClipDuration],
/// then offers playback and a retake.
class ClipRecorderPanel extends StatefulWidget {
  const ClipRecorderPanel({super.key, required this.onChanged});

  /// Called with the new clip, or null when the clip is discarded for a retake.
  final ValueChanged<File?> onChanged;

  @override
  State<ClipRecorderPanel> createState() => _ClipRecorderPanelState();
}

class _ClipRecorderPanelState extends State<ClipRecorderPanel> {
  Timer? _ticker;
  var _elapsed = Duration.zero;
  var _recording = false;
  File? _clip;

  /// Held from the first recording, as it cannot be looked up while disposing.
  ClipRecorder? _recorder;

  Future<void> _start() async {
    final services = context.services;
    final strings = context.strings;
    final recorder = _recorder ??= services.recorder;
    if (!await recorder.requestPermission()) {
      if (mounted) context.showMessage(strings.microphoneDenied);
      return;
    }
    if (!mounted) return;
    await _discard();
    try {
      await recorder.start(services.scratch.newClipPath());
    } on Exception catch (error) {
      if (mounted) context.showMessage(strings.recordingFailed('$error'));
      return;
    }
    if (!mounted) {
      await recorder.cancel();
      return;
    }
    setState(() {
      _recording = true;
      _elapsed = Duration.zero;
    });
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) => _tick());
  }

  void _tick() {
    setState(() => _elapsed += const Duration(milliseconds: 200));
    if (_elapsed >= maxClipDuration) {
      _stop();
    }
  }

  Future<void> _stop() async {
    _ticker?.cancel();
    final path = await _recorder?.stop();
    if (!mounted) {
      // Nobody is left to save or discard the clip.
      if (path != null) await _deleteIfPresent(File(path));
      return;
    }
    setState(() {
      _recording = false;
      _clip = path == null ? null : File(path);
    });
    widget.onChanged(_clip);
  }

  Future<void> _discard() async {
    final clip = _clip;
    if (clip == null) return;
    setState(() => _clip = null);
    widget.onChanged(null);
    await _deleteIfPresent(clip);
  }

  /// Discards a clip still being recorded; a finished clip belongs to the [ClipRecorderPanel.onChanged] listener.
  @override
  void dispose() {
    _ticker?.cancel();
    if (_recording) {
      _recorder?.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final colours = Theme.of(context).colorScheme;
    final secondsLeft = (maxClipDuration - _elapsed).inSeconds.clamp(0, maxClipDuration.inSeconds);
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.filled(
              iconSize: 64,
              style: IconButton.styleFrom(backgroundColor: colours.error, foregroundColor: colours.onError),
              tooltip: _recording ? strings.stop : (_clip == null ? strings.record : strings.recordAgain),
              icon: Icon(_recording ? Icons.stop : (_clip == null ? Icons.mic : Icons.replay)),
              onPressed: _recording ? _stop : _start,
            ),
            if (_clip != null && !_recording) ...[const SizedBox(width: 24), PlayButton(path: _clip!.path, size: 64)],
          ],
        ),
        const SizedBox(height: 8),
        if (_recording)
          Column(
            children: [
              LinearProgressIndicator(value: _elapsed.inMilliseconds / maxClipDuration.inMilliseconds),
              const SizedBox(height: 4),
              Text(strings.secondsLeft(secondsLeft)),
            ],
          ),
      ],
    );
  }
}

Future<void> _deleteIfPresent(File file) async {
  if (await file.exists()) {
    await file.delete();
  }
}
