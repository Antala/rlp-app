import 'dart:convert';
import 'dart:io';

/// Choices that persist between launches.
class AppSettings {
  const AppSettings({this.packId, this.script, this.region});

  /// Reads [file], treating a missing or damaged file as no choices made.
  static Future<AppSettings> load(File file) async {
    try {
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return AppSettings(
        packId: json['pack'] as String?,
        script: json['script'] as String?,
        region: json['region'] as String?,
      );
    } on IOException {
      return const AppSettings();
    } on FormatException {
      return const AppSettings();
    }
  }

  final String? packId;

  /// Script code that text is shown and typed in.
  final String? script;

  /// Country whose country-specific prompts are shown.
  final String? region;

  AppSettings copyWith({String? packId, String? script, String? region}) =>
      AppSettings(packId: packId ?? this.packId, script: script ?? this.script, region: region ?? this.region);

  Future<void> save(File file) => file.writeAsString(jsonEncode({'pack': packId, 'script': script, 'region': region}));
}
