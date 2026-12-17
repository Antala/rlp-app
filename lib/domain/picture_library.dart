import 'dart:convert';

import 'language_pack.dart';

/// The photos bundled with the app for any pack to name, each with the credit its licence asks for.
class PictureLibrary {
  const PictureLibrary({required this.source, required this.credits});

  /// Reads `credits.json`, failing with a [FormatException] on any other shape.
  factory PictureLibrary.parse(String text) {
    final json = jsonDecode(text);
    if (json is! Map<String, dynamic>) throw const FormatException('Expected an object');
    final source = json['source'];
    final entries = json['credits'];
    if (source is! Map<String, dynamic> || entries is! List) {
      throw const FormatException('Expected a source and a list of credits');
    }
    final credits = <String, String>{};
    for (final entry in entries) {
      final file = entry is Map ? entry['file'] : null;
      final credit = entry is Map ? entry['credit'] : null;
      if (file is! String || credit is! String || credit.trim().isEmpty) {
        throw FormatException('Expected a file and its credit', '$entry');
      }
      if (credits.containsKey(file)) throw FormatException('Credited twice', file);
      credits[file] = credit;
    }
    return PictureLibrary(
      source: PackSource(
        id: 'library',
        name: _text(source, 'name'),
        licence: _text(source, 'licence'),
        url: source['url'] as String?,
        attribution: source['attribution'] as String?,
      ),
      credits: credits,
    );
  }

  static const directory = 'assets/pictures/photos';
  static const creditsAsset = '$directory/credits.json';

  /// Where the photos come from, and under which licences.
  final PackSource source;

  /// Each photo's credit by file name, in library order.
  final Map<String, String> credits;

  Set<String> get names => credits.keys.toSet();

  static String assetOf(String name) => '$directory/$name';
}

String _text(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) throw FormatException('Expected text', key);
  return value;
}
