import 'language_pack.dart';
import 'recording.dart';
import 'speaker.dart';

/// The text to show for [prompt] in [script]: the pack's own, else the best
/// confirmed text from [recordings] of it, else empty.
String phraseText(Prompt prompt, String script, Iterable<Recording> recordings) {
  if (prompt.hasTextIn(script)) {
    return prompt.textIn(script);
  }
  final inScript = recordings.where((recording) => recording.script == script && recording.text.trim().isNotEmpty);
  for (final status in [TextStatus.validated, TextStatus.transcribed]) {
    final match = inScript.where((recording) => recording.textStatus == status).firstOrNull;
    if (match != null) {
      return match.text;
    }
  }
  return '';
}

/// A text a speaker can be asked to read aloud.
class ReadingText {
  const ReadingText({required this.text, required this.english, required this.promptId});

  final String text;
  final String? english;
  final String? promptId;
}

/// Texts in [script] to read aloud: the pack's prompts, then confirmed text
/// from speakers who allowed their work to be shown to others.
List<ReadingText> readingTexts({
  required LanguagePack pack,
  required String script,
  required Iterable<Recording> recordings,
  required Map<String, Speaker> speakers,
}) {
  final seen = <String>{};
  final texts = <ReadingText>[];
  void offer(String text, String? english, String? promptId) {
    if (seen.add(text.trim())) {
      texts.add(ReadingText(text: text.trim(), english: english, promptId: promptId));
    }
  }

  for (final prompt in pack.prompts.where((prompt) => prompt.hasTextIn(script))) {
    offer(prompt.textIn(script), prompt.english, prompt.id);
  }
  for (final recording in recordings) {
    final confirmed = recording.textStatus == TextStatus.transcribed || recording.textStatus == TextStatus.validated;
    final shareable = speakers[recording.speaker]?.allows(ConsentScope.phrasebook) ?? false;
    if (recording.script == script && confirmed && shareable && recording.text.trim().isNotEmpty) {
      offer(recording.text, recording.english, recording.promptId);
    }
  }
  return texts;
}
