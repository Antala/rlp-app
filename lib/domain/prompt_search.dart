import 'language_pack.dart';

final _wordBreak = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// Whether every word of [query] starts a word of the prompt's English or
/// keywords, or appears in [text], its text in the chosen script.
bool matchesSearch(Prompt prompt, String text, String query) {
  final englishWords = [
    for (final words in [prompt.english, ...prompt.keywords]) ..._stems(words),
  ];
  final lowerText = text.toLowerCase();
  return _stems(query)
      .every((word) => englishWords.any((english) => english.startsWith(word)) || lowerText.contains(word));
}

List<String> _stems(String words) => [
  for (final word in words.toLowerCase().split(_wordBreak))
    if (word.isNotEmpty) _singular(word),
];

String _singular(String word) {
  if (word.length > 4 && word.endsWith('ies')) return '${word.substring(0, word.length - 3)}y';
  if (word.length > 3 && word.endsWith('s') && !word.endsWith('ss')) return word.substring(0, word.length - 1);
  return word;
}
