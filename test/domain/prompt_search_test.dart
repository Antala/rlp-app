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

  test('reads words joined by an apostrophe or hyphen as one word, and as their parts', () {
    expect(matchesSearch(prompt("I don't know"), '', 'dont know'), isTrue);
    expect(matchesSearch(prompt('What is the Wi-Fi password?'), '', 'wifi'), isTrue);
    expect(matchesSearch(prompt('What is the Wi-Fi password?'), '', 'wi-fi'), isTrue);
    expect(matchesSearch(prompt('What is the Wi-Fi password?'), '', 'fi password'), isTrue);
  });

  test('ignores -es plural endings after s, x, ch and sh', () {
    expect(matchesSearch(prompt('Bus'), '', 'buses'), isTrue);
    expect(matchesSearch(prompt('Box'), '', 'boxes'), isTrue);
    expect(matchesSearch(prompt('Watch'), '', 'watches'), isTrue);
    expect(matchesSearch(prompt('Dish soap'), '', 'dishes'), isTrue);
  });

  test('keeps matching while an -ies word is typed', () {
    final nappies = prompt('I need nappies');
    for (final typed in ['napp', 'nappi', 'nappie', 'nappies', 'nappy']) {
      expect(matchesSearch(nappies, '', typed), isTrue, reason: typed);
    }
  });

  test('ignores macrons', () {
    expect(matchesSearch(prompt('Is there a Maori warden here?'), '', 'māori'), isTrue);
    expect(matchesSearch(prompt('Is there a Māori warden here?'), '', 'maori'), isTrue);
  });

  test('matches text in a script as typed, without English plural rules', () {
    expect(matchesSearch(prompt('Water'), 'dei kalies', 'kalies'), isTrue);
  });

  test('keeps combining marks inside a word of a script', () {
    // U+A926 KAYAH LI VOWEL UE is a combining mark between two letters.
    expect(matchesSearch(prompt('Water'), 'ꤊꤢ', 'ꤊ\uA926ꤢ'), isFalse);
  });
}
