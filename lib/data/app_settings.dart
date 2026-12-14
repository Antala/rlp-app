import 'dart:convert';
import 'dart:io';

/// Choices that persist between launches.
class AppSettings {
  const AppSettings({this.packId, this.script});

  /// Reads [file], treating a missing or damaged file as no choices made.
  static Future<AppSettings> load(File file) async {
    try {
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return AppSettings(packId: json['pack'] as String?, script: json['script'] as String?);
    } on IOException {
      return const AppSettings();
    } on FormatException {
      return const AppSettings();
    }
  }

  final String? packId;

  /// Script code that text is shown and typed in.
  final String? script;

  AppSettings copyWith({String? packId, String? script}) =>
      AppSettings(packId: packId ?? this.packId, script: script ?? this.script);

  Future<void> save(File file) => file.writeAsString(jsonEncode({'pack': packId, 'script': script}));
}
