import 'language_pack.dart';

final _wordBreak = RegExp(r'[^\p{L}\p{M}\p{N}-]+', unicode: true);
final _apostrophes = RegExp('[\'’]');
const _macrons = {'ā': 'a', 'ē': 'e', 'ī': 'i', 'ō': 'o', 'ū': 'u'};

/// Whether every word of [query] starts a word of the prompt's English or
/// keywords, singular or plural, or appears in [text], its text in the chosen script.
bool matchesSearch(Prompt prompt, String text, String query) {
  final englishWords = {
    for (final phrase in [prompt.english, ...prompt.keywords])
      for (final word in _words(phrase)) ...[word, _singular(word)],
  };
  final script = _normalised(text);
  return _words(query, splitHyphens: false).every(
    (word) =>
        englishWords.any((english) => english.startsWith(word) || english.startsWith(_singular(word))) ||
        script.contains(word),
  );
}

String _normalised(String text) =>
    text.toLowerCase().replaceAll(_apostrophes, '').replaceAllMapped(RegExp('[āēīōū]'), (match) => _macrons[match[0]]!);

/// The words of [text]; a hyphenated word counts joined and, unless
/// [splitHyphens] is false, as each of its parts.
Iterable<String> _words(String text, {bool splitHyphens = true}) sync* {
  for (final word in _normalised(text).split(_wordBreak)) {
    final joined = word.replaceAll('-', '');
    if (joined.isNotEmpty) yield joined;
    if (splitHyphens && word.contains('-')) yield* word.split('-').where((part) => part.isNotEmpty);
  }
}

String _singular(String word) {
  if (word.length > 4 && word.endsWith('ies')) return '${word.substring(0, word.length - 3)}y';
  if (RegExp(r'(s|x|ch|sh)es$').hasMatch(word)) return word.substring(0, word.length - 2);
  if (word.length > 3 && word.endsWith('s') && !word.endsWith('ss')) return word.substring(0, word.length - 1);
  return word;
}
