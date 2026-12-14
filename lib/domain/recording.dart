import 'package:flutter/foundation.dart';

import 'calendar_date.dart';

const recordingSampleRate = 16000;

enum TextStatus {
  /// No text.
  none,

  /// The text was shown to the speaker, who read it aloud.
  prompt,

  /// A person typed or confirmed the text after hearing the audio.
  transcribed,

  /// Another speaker checked the text.
  validated,
}

enum RecordingMode {
  /// Saying an English prompt from the pack in the speaker's language.
  phrase,

  /// Reading displayed text aloud.
  read,

  /// Saying an English sentence that is not a pack prompt.
  translate,

  /// Speaking freely.
  free,
}

/// Longest clip the app records; the speech models accept up to 40 s.
const maxClipDuration = Duration(seconds: 30);

const _unset = Object();

/// One clip, as a line of manifest.jsonl.
@immutable
class Recording {
  const Recording({
    required this.id,
    required this.language,
    required this.script,
    required this.text,
    required this.textStatus,
    required this.english,
    required this.mode,
    required this.promptId,
    required this.speaker,
    required this.durationSeconds,
    required this.recordedOn,
    required this.appVersion,
  });

  factory Recording.fromJson(Map<String, dynamic> json) => Recording(
    id: json['id'] as String,
    language: json['language'] as String,
    script: json['script'] as String,
    text: json['text'] as String,
    textStatus: TextStatus.values.byName(json['text_status'] as String),
    english: json['english'] as String?,
    mode: RecordingMode.values.byName(json['mode'] as String),
    promptId: json['prompt_id'] as String?,
    speaker: json['speaker'] as String,
    durationSeconds: (json['duration_s'] as num).toDouble(),
    recordedOn: CalendarDate.parse(json['recorded_on'] as String),
    appVersion: json['app_version'] as String,
  );

  final String id;

  /// A pack language code, or `und` when the speaker's variety is not listed.
  final String language;
  final String script;
  final String text;
  final TextStatus textStatus;
  final String? english;
  final RecordingMode mode;
  final String? promptId;
  final String speaker;
  final double durationSeconds;
  final CalendarDate recordedOn;
  final String appVersion;

  String get audioPath => 'audio/$id.wav';

  Recording copyWith({
    String? text,
    TextStatus? textStatus,
    Object? english = _unset,
    RecordingMode? mode,
    Object? promptId = _unset,
    double? durationSeconds,
  }) => Recording(
    id: id,
    language: language,
    script: script,
    text: text ?? this.text,
    textStatus: textStatus ?? this.textStatus,
    english: english == _unset ? this.english : english as String?,
    mode: mode ?? this.mode,
    promptId: promptId == _unset ? this.promptId : promptId as String?,
    speaker: speaker,
    durationSeconds: durationSeconds ?? this.durationSeconds,
    recordedOn: recordedOn,
    appVersion: appVersion,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'audio': audioPath,
    'language': language,
    'script': script,
    'text': text,
    'text_status': textStatus.name,
    'english': english,
    'mode': mode.name,
    'prompt_id': promptId,
    'speaker': speaker,
    'duration_s': durationSeconds.toDouble(),
    'sample_rate': recordingSampleRate,
    'recorded_on': recordedOn.toString(),
    'app_version': appVersion,
  };

  @override
  bool operator ==(Object other) => other is Recording && mapEquals(other.toJson(), toJson());

  @override
  int get hashCode => Object.hash(id, text, textStatus);
}
