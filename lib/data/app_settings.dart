import 'dart:convert';
import 'dart:io';

/// Choices that persist between launches.
class AppSettings {
  const AppSettings({this.packId, this.script, this.region, this.updateOnMobileData = false, this.checkers = const {}});

  /// Reads [file], treating a missing or damaged file as no choices made.
  static Future<AppSettings> load(File file) async {
    try {
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return AppSettings(
        packId: json['pack'] as String?,
        script: json['script'] as String?,
        region: json['region'] as String?,
        updateOnMobileData: json['update_on_mobile_data'] as bool? ?? false,
        checkers: Map<String, String>.from(json['checkers'] as Map? ?? const {}),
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

  /// Whether language updates may download on a metered network, such as mobile data.
  final bool updateOnMobileData;

  /// The id of the speaker last chosen to check, by pack id.
  final Map<String, String> checkers;

  AppSettings copyWith({
    String? packId,
    String? script,
    String? region,
    bool? updateOnMobileData,
    Map<String, String>? checkers,
  }) => AppSettings(
    packId: packId ?? this.packId,
    script: script ?? this.script,
    region: region ?? this.region,
    updateOnMobileData: updateOnMobileData ?? this.updateOnMobileData,
    checkers: checkers ?? this.checkers,
  );

  Future<void> save(File file) => file.writeAsString(
    jsonEncode({
      'pack': packId,
      'script': script,
      'region': region,
      'update_on_mobile_data': updateOnMobileData,
      'checkers': checkers,
    }),
  );
}
