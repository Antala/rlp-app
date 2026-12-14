import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/domain/prompt_search.dart';

void main() {
  Prompt prompt(String english, {List<String> keywords = const []}) =>
      Prompt(id: 'p', topic: 't', english: english, text: const {}, keywords: keywords);

  test('an empty search matches everything', () {
    expect(matchesSearch(prompt('My child is sick'), '', '  '), isTrue);
  });

  test('matches every word in any order, ignoring case and punctuation', () {
    final sick = prompt('My child is sick');
    expect(matchesSearch(sick, '', 'child sick'), isTrue);
    expect(matchesSearch(sick, '', 'SICK, child!'), isTrue);
    expect(matchesSearch(sick, '', 'child hungry'), isFalse);
  });

  test('matches the start of a word, not the middle', () {
    expect(matchesSearch(prompt('I need to see a doctor'), '', 'doc'), isTrue);
    expect(matchesSearch(prompt('How much is the price?'), '', 'rice'), isFalse);
  });

  test('ignores plural endings', () {
    expect(matchesSearch(prompt('I need nappies'), '', 'nappy'), isTrue);
    expect(matchesSearch(prompt('Nappy'), '', 'nappies'), isTrue);
    expect(matchesSearch(prompt('Where can I buy the school uniforms?'), '', 'uniform'), isTrue);
    expect(matchesSearch(prompt('Bus'), '', 'bus'), isTrue);
  });

  test('matches keywords', () {
    final fever = prompt('I have a fever', keywords: ['temperature', 'hot']);
    expect(matchesSearch(fever, '', 'temperature'), isTrue);
    expect(matchesSearch(fever, '', 'high temperature'), isFalse);
  });

  test('matches text in a script anywhere in it, as a script may not space its words', () {
    expect(matchesSearch(prompt('Water'), 'ꤊꤢꤛꤢ', 'ꤢꤛ'), isTrue);
    expect(matchesSearch(prompt('Water'), 'ꤊꤢꤛꤢ', 'ꤜ'), isFalse);
  });
}
