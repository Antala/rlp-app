import 'package:flutter/foundation.dart';

import 'calendar_date.dart';

/// What a speaker has agreed their recordings may be used for.
enum ConsentScope {
  /// May be played to others in the phrasebook.
  phrasebook,

  /// May train speech or translation models.
  training,

  /// May be shared outside the project.
  share,
}

/// A consented speaker, known only by a random id. Holds no name, contact or
/// location by design.
@immutable
class Speaker {
  const Speaker({
    required this.id,
    required this.variety,
    required this.scopes,
    required this.hasConsentAudio,
    required this.consentedOn,
    this.consentVersion,
    this.withdrawn = false,
  });

  factory Speaker.fromJson(Map<String, dynamic> json) => Speaker(
    id: json['speaker'] as String,
    variety: json['variety'] as String,
    scopes: {for (final name in (json['scopes'] as List).cast<String>()) ConsentScope.values.byName(name)},
    hasConsentAudio: json['consent_audio'] != null,
    consentedOn: CalendarDate.parse(json['consented_on'] as String),
    consentVersion: json['consent_version'] as String?,
    withdrawn: json['withdrawn'] as bool,
  );

  final String id;

  /// A pack language code, `other` or `unknown`.
  final String variety;
  final Set<ConsentScope> scopes;
  final bool hasConsentAudio;
  final CalendarDate consentedOn;

  /// The version of the pack's consent explanation the speaker heard; null for a speaker registered before versions.
  final String? consentVersion;
  final bool withdrawn;

  String? get consentAudioPath => hasConsentAudio ? 'consent/$id.wav' : null;

  bool allows(ConsentScope scope) => !withdrawn && scopes.contains(scope);

  /// The speaker after withdrawing consent: no scope applies and the consent
  /// audio is gone.
  Speaker withdraw() => copyWith(withdrawn: true, scopes: const {}, hasConsentAudio: false);

  Speaker copyWith({Set<ConsentScope>? scopes, bool? hasConsentAudio, bool? withdrawn}) => Speaker(
    id: id,
    variety: variety,
    scopes: scopes ?? this.scopes,
    hasConsentAudio: hasConsentAudio ?? this.hasConsentAudio,
    consentedOn: consentedOn,
    consentVersion: consentVersion,
    withdrawn: withdrawn ?? this.withdrawn,
  );

  Map<String, dynamic> toJson() => {
    'speaker': id,
    'variety': variety,
    'scopes': [
      for (final scope in ConsentScope.values)
        if (scopes.contains(scope)) scope.name,
    ],
    'consent_audio': consentAudioPath,
    'consented_on': consentedOn.toString(),
    'consent_version': consentVersion,
    'withdrawn': withdrawn,
  };

  @override
  bool operator ==(Object other) =>
      other is Speaker &&
      other.id == id &&
      other.variety == variety &&
      setEquals(other.scopes, scopes) &&
      other.hasConsentAudio == hasConsentAudio &&
      other.consentedOn == consentedOn &&
      other.consentVersion == consentVersion &&
      other.withdrawn == withdrawn;

  @override
  int get hashCode => Object.hash(
    id,
    variety,
    Object.hashAllUnordered(scopes),
    hasConsentAudio,
    consentedOn,
    consentVersion,
    withdrawn,
  );
}
