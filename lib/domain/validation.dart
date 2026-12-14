import 'package:flutter/foundation.dart';

enum Verdict { ok, bad }

/// One speaker's check of another's recording, as a line of validations.jsonl.
@immutable
class Validation {
  const Validation({
    required this.recording,
    required this.validator,
    required this.verdict,
    required this.correctedText,
  });

  factory Validation.fromJson(Map<String, dynamic> json) => Validation(
    recording: json['recording'] as String,
    validator: json['validator'] as String,
    verdict: Verdict.values.byName(json['verdict'] as String),
    correctedText: json['corrected_text'] as String?,
  );

  final String recording;

  /// The validating speaker's id.
  final String validator;
  final Verdict verdict;
  final String? correctedText;

  Map<String, dynamic> toJson() => {
    'recording': recording,
    'validator': validator,
    'verdict': verdict.name,
    'corrected_text': correctedText,
  };

  @override
  bool operator ==(Object other) =>
      other is Validation &&
      other.recording == recording &&
      other.validator == validator &&
      other.verdict == verdict &&
      other.correctedText == correctedText;

  @override
  int get hashCode => Object.hash(recording, validator, verdict, correctedText);
}
