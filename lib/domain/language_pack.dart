import 'dart:convert';

/// Language codes the app itself uses for speech of no listed variety.
const reservedLanguageCodes = {'und', 'other', 'unknown'};

class LanguagePackException implements Exception {
  LanguagePackException(this.message);

  final String message;

  @override
  String toString() => 'LanguagePackException: $message';
}

/// A pack in a format newer than this app reads.
class PackFormatTooNewException extends LanguagePackException {
  PackFormatTooNewException(this.format) : super('Pack format $format needs a newer app');

  final int format;
}

/// The one pack format this app reads.
const packFormat = 1;

/// The most the files a pack lists may hold together, on the phone and on the server.
const packFilesLimit = 64 * 1024 * 1024;

/// A pack id names directories and keys, so it is lower case and cannot leave a directory.
final packIdPattern = RegExp(r'^[a-z0-9][a-z0-9-]{0,63}$');

/// A path inside a pack: lower case, as iOS file systems ignore case, and never leaving the pack.
final _pathPattern = RegExp(r'^[a-z0-9][a-z0-9._-]*(/[a-z0-9][a-z0-9._-]*)*$');

/// A library picture's name: one file name.
final _libraryNamePattern = RegExp(r'^[a-z0-9][a-z0-9._-]*$');

/// A group of prompts, such as health or shopping, in the order the pack lists them.
class PromptTopic {
  const PromptTopic({required this.id, required this.english, required this.icon, required this.text});

  final String id;
  final String english;

  /// One of the icon names the app knows; any other shows a default icon.
  final String icon;

  /// The topic's name keyed by script code.
  final Map<String, String> text;

  String textIn(String script) => text[script] ?? '';
}

class PackLanguage {
  const PackLanguage({required this.code, required this.name});

  final String code;
  final String name;
}

/// Where a pack's text or pictures come from, and under which licence.
class PackSource {
  const PackSource({required this.id, required this.name, required this.licence, this.url, this.attribution});

  final String id;
  final String name;

  /// SPDX licence identifier, such as `CC-BY-SA-4.0`.
  final String licence;
  final String? url;

  /// The credit the licence asks for, shown with the app's licences.
  final String? attribution;
}

/// A picture a prompt or badge shows: one from the app's library, or one of the pack's own files.
sealed class PackPicture {
  const PackPicture();
}

/// A photo from the library bundled with the app, which credits it.
final class LibraryPicture extends PackPicture {
  const LibraryPicture(this.name);

  /// The file name in the library.
  final String name;
}

/// A picture the pack carries, from one of the pack's sources.
final class FilePicture extends PackPicture {
  const FilePicture({required this.path, required this.source, required this.credit});

  /// A path the pack lists.
  final String path;

  /// The id of one of the pack's sources.
  final String source;

  /// The credit this picture's licence asks for, such as its title, author and licence.
  final String credit;
}

/// One file a pack carries, with the size and checksum it must match.
class PackFile {
  const PackFile({required this.path, required this.bytes, required this.sha256});

  final String path;
  final int bytes;

  /// Lower-case hex SHA-256 of the whole file.
  final String sha256;
}

/// A font a pack carries for one of its scripts.
class PackFont {
  const PackFont({required this.name, required this.files, required this.licence});

  /// The font's own name, for its licence.
  final String name;

  /// The paths of its font files, such as a regular and a bold.
  final List<String> files;

  /// The path of its licence text.
  final String licence;
}

/// A country a pack has country-specific prompts for.
class PackRegion {
  const PackRegion({required this.code, required this.name});

  /// ISO 3166-1 alpha-2 code, such as `NZ`.
  final String code;
  final String name;
}

class PackScript {
  const PackScript({required this.code, required this.name, this.font});

  /// ISO 15924 code, such as `Kali`.
  final String code;
  final String name;

  /// The font the pack carries for this script, or null for the system font.
  final PackFont? font;
}

/// One file of a speech model, with the size and checksum it must match.
class ModelFile {
  const ModelFile({required this.name, required this.bytes, required this.sha256});

  final String name;
  final int bytes;

  /// Lower-case hex SHA-256 of the whole file.
  final String sha256;
}

/// The consent explanation in one of the pack's languages.
class ConsentTranslation {
  const ConsentTranslation({required this.text, this.audio});

  final String text;

  /// The path of the explanation spoken; null only in a placeholder.
  final String? audio;
}

/// What a speaker is told before agreeing to anything: who holds their recordings and where they go.
class ConsentExplanation {
  const ConsentExplanation({
    required this.version,
    required this.english,
    this.placeholder = false,
    this.languages = const {},
  });

  /// Recorded with each speaker who heard this explanation.
  final String version;

  /// Whether this stands in for an explanation the community has not yet agreed, so must not be used with real speakers.
  final bool placeholder;
  final String english;

  /// The explanation keyed by pack language code.
  final Map<String, ConsentTranslation> languages;

  ConsentTranslation? inLanguage(String code) => languages[code];

  List<String> get audio => [for (final translation in languages.values) ?translation.audio];
}

class AsrModelInfo {
  const AsrModelInfo({
    required this.id,
    required this.languages,
    required this.url,
    required this.files,
    required this.licence,
    required this.sizeMegabytes,
  });

  final String id;

  /// Language codes the model was trained on.
  final List<String> languages;

  /// Base URL that each of [files] is downloaded from.
  final String url;
  final List<ModelFile> files;
  final String licence;
  final int sizeMegabytes;

  List<String> get fileUrls => [for (final file in files) '$url/${file.name}'];

  int get totalBytes => files.fold(0, (total, file) => total + file.bytes);
}

class Prompt {
  const Prompt({
    required this.id,
    required this.topic,
    required this.english,
    required this.text,
    this.regions = const [],
    this.keywords = const [],
    this.picture,
  });

  final String id;

  /// The id of one of the pack's topics.
  final String topic;

  /// Codes of the countries the prompt is for; empty when it suits any country.
  final List<String> regions;
  final String english;

  /// English words a search for this prompt might use that its English does not.
  final List<String> keywords;

  /// Text keyed by script code.
  final Map<String, String> text;

  /// A picture to point at; null when the prompt has none.
  final PackPicture? picture;

  /// The text in [script], empty when the community has not written it yet.
  String textIn(String script) => text[script] ?? '';

  bool hasTextIn(String script) => textIn(script).trim().isNotEmpty;
}

/// Everything the app knows about one language, loaded from a JSON pack so
/// that adding a language needs no code.
class LanguagePack {
  const LanguagePack({
    required this.id,
    this.version = '',
    required this.name,
    this.files = const [],
    required this.consentExplanation,
    required this.languages,
    required this.scripts,
    required this.asrModels,
    required this.topics,
    required this.prompts,
    this.regions = const [],
    this.sources = const [],
    this.badges = const [],
    this.completionBadge,
  });

  /// Parses and validates a pack, throwing [LanguagePackException] on any fault.
  factory LanguagePack.parse(String source) {
    final Object? json;
    try {
      json = jsonDecode(source);
    } on FormatException catch (error) {
      throw LanguagePackException('Not JSON: ${error.message}');
    }
    final reader = _Reader(json, 'pack');
    _requireFormat(reader);
    return _validated(
      LanguagePack(
        id: _id(reader),
        version: _version(reader),
        name: reader.string('name'),
        files: reader.list('files').map(_packFile).toList(),
        consentExplanation: _consentExplanation(
          reader.optionalObject('consent_explanation') ??
              (throw LanguagePackException('A pack needs a consent explanation in consent_explanation')),
        ),
        languages: reader.list('languages').map(_language).toList(),
        scripts: reader.list('scripts').map(_script).toList(),
        asrModels: reader.list('asr_models').map(_asrModel).toList(),
        topics: reader.list('topics').map(_topic).toList(),
        regions: reader.optionalList('regions')?.map(_region).toList() ?? const [],
        sources: reader.optionalList('sources')?.map(_source).toList() ?? const [],
        badges: reader.optionalList('badges')?.map(_picture).toList() ?? const [],
        completionBadge: switch (reader.optionalObject('completion_badge')) {
          final completion? => _picture(completion),
          null => null,
        },
        prompts: reader.list('prompts').map(_prompt).toList(),
      ),
    );
  }

  final String id;

  /// Changes whenever the pack does; compared only for equality.
  final String version;
  final String name;

  /// Every file the pack carries besides `pack.json`.
  final List<PackFile> files;
  final ConsentExplanation consentExplanation;
  final List<PackLanguage> languages;
  final List<PackScript> scripts;
  final List<AsrModelInfo> asrModels;
  final List<PromptTopic> topics;
  final List<Prompt> prompts;

  /// The countries prompts may be for, the first being the default.
  final List<PackRegion> regions;

  final List<PackSource> sources;

  /// Symbols for milestone badges, chosen by the community whose language this is.
  final List<PackPicture> badges;

  /// The symbol for having recorded every prompt, if the community chose one.
  final PackPicture? completionBadge;

  /// The symbols for [count] milestones: [badges] in turn, the last being [completionBadge] when set.
  /// A milestone with no symbol is null.
  List<PackPicture?> badgeSymbols(int count) => [
    for (var index = 0; index < count; index++)
      if (index == count - 1 && completionBadge != null)
        completionBadge
      else if (badges.isNotEmpty)
        badges[index % badges.length]
      else
        null,
  ];

  /// Every picture a prompt or badge shows, with what shows it.
  Iterable<(String, PackPicture)> get _pictures => [
    for (final prompt in prompts)
      if (prompt.picture case final picture?) ('Prompt ${prompt.id}', picture),
    for (final (index, badge) in badges.indexed) ('Badge ${index + 1}', badge),
    if (completionBadge case final completion?) ('Completion badge', completion),
  ];

  /// The sources at least one of the pack's own pictures comes from, in pack order.
  List<PackSource> get pictureSources {
    final used = {
      for (final (_, picture) in _pictures)
        if (picture case FilePicture(:final source)) source,
    };
    return [
      for (final source in sources)
        if (used.contains(source.id)) source,
    ];
  }

  /// Throws [LanguagePackException], naming the picture, unless every library picture is one of [names].
  void requireLibrary(Set<String> names) {
    for (final (owner, picture) in _pictures) {
      if (picture case LibraryPicture(:final name) when !names.contains(name)) {
        throw LanguagePackException('$owner names missing library picture $name');
      }
    }
  }

  /// The font family the app registers [scriptCode]'s font under, or null when the script has none.
  String? fontFamily(String scriptCode) => script(scriptCode).font == null ? null : '$id/$scriptCode';

  List<String> get languageCodes => [for (final language in languages) language.code];

  String languageName(String code) => languages.where((language) => language.code == code).firstOrNull?.name ?? code;

  PackScript script(String code) => scripts.firstWhere((script) => script.code == code);

  PromptTopic topic(String id) => topics.firstWhere((topic) => topic.id == id);

  /// The prompts that suit any country, and those for [region].
  List<Prompt> promptsIn(String? region) => [
    for (final prompt in prompts)
      if (prompt.regions.isEmpty || prompt.regions.contains(region)) prompt,
  ];
}

PackLanguage _language(_Reader reader) => PackLanguage(code: reader.string('code'), name: reader.string('name'));

/// Reads `format` before anything else, so that a newer pack is refused as such whatever else it holds.
void _requireFormat(_Reader reader) {
  final format = reader.integer('format');
  if (format > packFormat) throw PackFormatTooNewException(format);
  if (format != packFormat) throw LanguagePackException('${reader.path}.format: expected $packFormat');
}

String _id(_Reader reader) {
  final id = reader.string('id');
  if (!packIdPattern.hasMatch(id)) {
    throw LanguagePackException('${reader.path}.id: expected lower-case letters, digits and hyphens, at most 64');
  }
  return id;
}

const _versionLimit = 64;

String _version(_Reader reader) {
  final version = reader.string('version');
  if (version.runes.length > _versionLimit) {
    throw LanguagePackException('${reader.path}.version: expected at most $_versionLimit characters');
  }
  return version;
}

String _path(_Reader reader, String key) {
  final path = reader.string(key);
  if (!_pathPattern.hasMatch(path) || path.split('/').contains('..') || path == 'pack.json') {
    throw LanguagePackException('${reader.path}.$key: $path is not a lower-case path inside the pack');
  }
  return path;
}

PackFile _packFile(_Reader reader) =>
    PackFile(path: _path(reader, 'path'), bytes: _fileSize(reader), sha256: _fileChecksum(reader));

PackScript _script(_Reader reader) => PackScript(
  code: reader.string('code'),
  name: reader.optionalString('name') ?? reader.string('code'),
  font: switch (reader.optionalObject('font')) {
    final font? => _font(font),
    null => null,
  },
);

PackFont _font(_Reader reader) {
  final files = reader.strings('files');
  if (files.isEmpty) throw LanguagePackException('${reader.path}.files: expected at least one font file');
  return PackFont(name: reader.string('name'), files: files, licence: reader.string('licence'));
}

AsrModelInfo _asrModel(_Reader reader) => AsrModelInfo(
  id: reader.string('id'),
  languages: reader.strings('languages'),
  url: reader.string('url'),
  files: reader.list('files').map(_modelFile).toList(),
  licence: reader.string('licence'),
  sizeMegabytes: reader.integer('size_mb'),
);

final _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

ModelFile _modelFile(_Reader reader) =>
    ModelFile(name: reader.string('name'), bytes: _fileSize(reader), sha256: _fileChecksum(reader));

int _fileSize(_Reader reader) {
  final bytes = reader.integer('bytes');
  if (bytes <= 0) {
    throw LanguagePackException('${reader.path}.bytes: expected a positive size');
  }
  return bytes;
}

String _fileChecksum(_Reader reader) {
  final checksum = reader.string('sha256');
  if (!_sha256Pattern.hasMatch(checksum)) {
    throw LanguagePackException('${reader.path}.sha256: expected 64 lower-case hex digits');
  }
  return checksum;
}

// The server and the dataset builder refuse a speaker whose version is longer, counting code points.
const _consentVersionLimit = 64;

String _consentVersion(_Reader reader) {
  final version = reader.string('version');
  if (version.runes.length > _consentVersionLimit) {
    throw LanguagePackException('${reader.path}.version: expected at most $_consentVersionLimit characters');
  }
  if (version.trim() != version) {
    throw LanguagePackException('${reader.path}.version: expected no space before or after');
  }
  return version;
}

ConsentExplanation _consentExplanation(_Reader reader) {
  final placeholder = reader.optionalBoolean('placeholder') ?? false;
  final languages = reader.optionalObjectMap('languages') ?? const {};
  return ConsentExplanation(
    version: _consentVersion(reader),
    placeholder: placeholder,
    english: reader.string('english'),
    languages: {
      for (final MapEntry(key: code, value: translation) in languages.entries)
        code: ConsentTranslation(
          text: translation.string('text'),
          audio: switch (translation.optionalString('audio')) {
            final audio? => audio,
            null when placeholder => null,
            null => throw LanguagePackException('${translation.path}.audio: only a placeholder may leave out audio'),
          },
        ),
    },
  );
}

PromptTopic _topic(_Reader reader) => PromptTopic(
  id: reader.string('id'),
  english: reader.string('english'),
  icon: reader.optionalString('icon') ?? '',
  text: reader.optionalStringMap('text') ?? const {},
);

PackSource _source(_Reader reader) => PackSource(
  id: reader.string('id'),
  name: reader.string('name'),
  licence: reader.string('licence'),
  url: reader.optionalString('url'),
  attribution: reader.optionalString('attribution'),
);

PackPicture _picture(_Reader reader) {
  final library = reader.optionalString('library');
  final file = reader.optionalString('file');
  if ((library == null) == (file == null)) {
    throw LanguagePackException('${reader.path}: expected exactly one of library and file');
  }
  if (library != null) {
    if (!_libraryNamePattern.hasMatch(library)) {
      throw LanguagePackException('${reader.path}.library: $library is not a library file name');
    }
    return LibraryPicture(library);
  }
  return FilePicture(path: _path(reader, 'file'), source: reader.string('source'), credit: reader.string('credit'));
}

PackRegion _region(_Reader reader) => PackRegion(code: reader.string('code'), name: reader.string('name'));

Prompt _prompt(_Reader reader) {
  final picture = reader.optionalObject('picture');
  final regions = reader.optionalStrings('regions');
  if (regions != null && regions.isEmpty) {
    throw LanguagePackException('${reader.path}: lists no countries; leave regions out to suit any country');
  }
  return Prompt(
    id: reader.string('id'),
    topic: reader.string('topic'),
    english: reader.string('english'),
    text: reader.stringMap('text'),
    regions: regions ?? const [],
    keywords: reader.optionalStrings('keywords') ?? const [],
    picture: picture == null ? null : _picture(picture),
  );
}

LanguagePack _validated(LanguagePack pack) {
  _requireFilesListed(pack);
  if (pack.languages.isEmpty) {
    throw LanguagePackException('A pack needs at least one language');
  }
  if (pack.scripts.isEmpty) {
    throw LanguagePackException('A pack needs at least one script');
  }
  final reserved = pack.languageCodes.where(reservedLanguageCodes.contains);
  if (reserved.isNotEmpty) {
    throw LanguagePackException('Reserved language code: ${reserved.first}');
  }
  final scriptCodes = {for (final script in pack.scripts) script.code};
  if (pack.topics.isEmpty) {
    throw LanguagePackException('A pack needs at least one topic');
  }
  final topicIds = <String>{};
  for (final topic in pack.topics) {
    if (!topicIds.add(topic.id)) {
      throw LanguagePackException('Duplicate topic id: ${topic.id}');
    }
    final unknownScripts = topic.text.keys.where((script) => !scriptCodes.contains(script));
    if (unknownScripts.isNotEmpty) {
      throw LanguagePackException('Topic ${topic.id} uses undeclared script ${unknownScripts.first}');
    }
  }
  final sourceIds = <String>{};
  for (final source in pack.sources) {
    if (!sourceIds.add(source.id)) {
      throw LanguagePackException('Duplicate source id: ${source.id}');
    }
  }
  for (final (owner, picture) in pack._pictures) {
    if (picture case FilePicture(:final source) when !sourceIds.contains(source)) {
      throw LanguagePackException('$owner has a picture from unlisted source $source');
    }
  }
  final regionCodes = <String>{};
  for (final region in pack.regions) {
    if (!RegExp(r'^[A-Z]{2}$').hasMatch(region.code)) {
      throw LanguagePackException('Country code ${region.code} is not two capital letters');
    }
    if (!regionCodes.add(region.code)) {
      throw LanguagePackException('Duplicate country: ${region.code}');
    }
  }
  for (final prompt in pack.prompts) {
    final unknown = prompt.regions.where((code) => !regionCodes.contains(code)).firstOrNull;
    if (unknown != null) {
      throw LanguagePackException('Prompt ${prompt.id} is for undeclared country $unknown');
    }
  }
  final stray = pack.prompts.where((prompt) => !topicIds.contains(prompt.topic)).firstOrNull;
  if (stray != null) {
    throw LanguagePackException('Prompt ${stray.id} names undeclared topic ${stray.topic}');
  }
  final usedTopics = {for (final prompt in pack.prompts) prompt.topic};
  final emptyTopic = topicIds.where((id) => !usedTopics.contains(id)).firstOrNull;
  if (emptyTopic != null) {
    throw LanguagePackException('Topic $emptyTopic has no prompts');
  }
  final promptIds = <String>{};
  for (final prompt in pack.prompts) {
    if (!promptIds.add(prompt.id)) {
      throw LanguagePackException('Duplicate prompt id: ${prompt.id}');
    }
    final unknownScripts = prompt.text.keys.where((script) => !scriptCodes.contains(script));
    if (unknownScripts.isNotEmpty) {
      throw LanguagePackException('Prompt ${prompt.id} uses undeclared script ${unknownScripts.first}');
    }
  }
  final explained = pack.consentExplanation.languages.keys;
  final undeclared = explained.where((code) => !pack.languageCodes.contains(code)).firstOrNull;
  if (undeclared != null) {
    throw LanguagePackException('Consent explanation names undeclared language $undeclared');
  }
  final unexplained = pack.languageCodes.where((code) => !explained.contains(code)).firstOrNull;
  if (unexplained != null && !pack.consentExplanation.placeholder) {
    throw LanguagePackException('Consent explanation has nothing in $unexplained');
  }
  for (final model in pack.asrModels) {
    final unknown = model.languages.where((code) => !pack.languageCodes.contains(code));
    if (unknown.isNotEmpty) {
      throw LanguagePackException('Model ${model.id} names undeclared language ${unknown.first}');
    }
  }
  return pack;
}

/// Throws unless each path is listed once, every path the pack names is listed, and the files fit the limit.
void _requireFilesListed(LanguagePack pack) {
  final listed = <String>{};
  var total = 0;
  for (final file in pack.files) {
    if (!listed.add(file.path)) throw LanguagePackException('File ${file.path} is listed twice');
    // Check each size before adding it, so that the total cannot wrap around.
    if (file.bytes > packFilesLimit - total) {
      throw LanguagePackException('The files hold more than ${packFilesLimit ~/ (1024 * 1024)} MiB');
    }
    total += file.bytes;
  }
  final named = [
    for (final script in pack.scripts)
      if (script.font case final font?) ...[
        for (final file in font.files) ('Font of script ${script.code}', file),
        ('Font licence of script ${script.code}', font.licence),
      ],
    for (final MapEntry(key: code, value: translation) in pack.consentExplanation.languages.entries)
      if (translation.audio case final audio?) ('Consent audio in $code', audio),
    for (final (owner, picture) in pack._pictures)
      if (picture case FilePicture(:final path)) ('$owner picture', path),
  ];
  for (final (owner, path) in named) {
    if (!listed.contains(path)) throw LanguagePackException('$owner names unlisted file $path');
  }
}

/// Reads typed fields from decoded JSON, naming the path of any fault.
class _Reader {
  _Reader(Object? json, this.path)
    : _json = json is Map<String, dynamic> ? json : throw LanguagePackException('$path: expected an object');

  final Map<String, dynamic> _json;
  final String path;

  String string(String key) {
    final value = _json[key];
    if (value is! String || value.trim().isEmpty) {
      throw LanguagePackException('$path.$key: expected non-empty text');
    }
    return value;
  }

  String? optionalString(String key) {
    if (_json[key] == null) {
      return null;
    }
    return string(key);
  }

  int integer(String key) {
    final value = _json[key];
    if (value is! int) {
      throw LanguagePackException('$path.$key: expected a whole number');
    }
    return value;
  }

  bool? optionalBoolean(String key) {
    final value = _json[key];
    if (value != null && value is! bool) {
      throw LanguagePackException('$path.$key: expected true or false');
    }
    return value as bool?;
  }

  _Reader? optionalObject(String key) => _json[key] == null ? null : _Reader(_json[key], '$path.$key');

  List<_Reader> list(String key) {
    final value = _json[key];
    if (value is! List) {
      throw LanguagePackException('$path.$key: expected a list');
    }
    return [for (var index = 0; index < value.length; index++) _Reader(value[index], '$path.$key[$index]')];
  }

  List<String> strings(String key) {
    final value = _json[key];
    if (value is! List || value.any((item) => item is! String)) {
      throw LanguagePackException('$path.$key: expected a list of text');
    }
    return value.cast<String>();
  }

  Map<String, String> stringMap(String key) {
    final value = _json[key];
    if (value is! Map || value.values.any((item) => item is! String)) {
      throw LanguagePackException('$path.$key: expected an object of text');
    }
    return value.cast<String, String>();
  }

  Map<String, _Reader>? optionalObjectMap(String key) {
    final value = _json[key];
    if (value == null) {
      return null;
    }
    if (value is! Map<String, dynamic>) {
      throw LanguagePackException('$path.$key: expected an object');
    }
    return {for (final entry in value.entries) entry.key: _Reader(entry.value, '$path.$key.${entry.key}')};
  }

  List<_Reader>? optionalList(String key) => _json[key] == null ? null : list(key);

  List<String>? optionalStrings(String key) => _json[key] == null ? null : strings(key);

  Map<String, String>? optionalStringMap(String key) {
    if (_json[key] == null) {
      return null;
    }
    return stringMap(key);
  }
}
