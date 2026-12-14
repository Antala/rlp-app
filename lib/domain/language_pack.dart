import 'dart:convert';

/// Language codes the app itself uses for speech of no listed variety.
const reservedLanguageCodes = {'und', 'other', 'unknown'};

class LanguagePackException implements Exception {
  LanguagePackException(this.message);

  final String message;

  @override
  String toString() => 'LanguagePackException: $message';
}

enum PromptCategory { health, school, government, everyday }

class PackLanguage {
  const PackLanguage({required this.code, required this.name});

  final String code;
  final String name;
}

class PackScript {
  const PackScript({required this.code, required this.name, this.font});

  /// ISO 15924 code, such as `Kali`.
  final String code;
  final String name;

  /// Font family bundled with the app, or null for the system font.
  final String? font;
}

/// One file of a speech model, with the size and checksum it must match.
class ModelFile {
  const ModelFile({required this.name, required this.bytes, required this.sha256});

  final String name;
  final int bytes;

  /// Lower-case hex SHA-256 of the whole file.
  final String sha256;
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
  const Prompt({required this.id, required this.category, required this.english, required this.text});

  final String id;
  final PromptCategory category;
  final String english;

  /// Text keyed by script code.
  final Map<String, String> text;

  /// The text in [script], empty when the community has not written it yet.
  String textIn(String script) => text[script] ?? '';

  bool hasTextIn(String script) => textIn(script).trim().isNotEmpty;
}

/// Everything the app knows about one language, loaded from a JSON pack so
/// that adding a language needs no code.
class LanguagePack {
  const LanguagePack({
    required this.id,
    required this.name,
    required this.languages,
    required this.scripts,
    required this.asrModels,
    required this.prompts,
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
    return _validated(
      LanguagePack(
        id: reader.string('id'),
        name: reader.string('name'),
        languages: reader.list('languages').map(_language).toList(),
        scripts: reader.list('scripts').map(_script).toList(),
        asrModels: reader.list('asr_models').map(_asrModel).toList(),
        prompts: reader.list('prompts').map(_prompt).toList(),
      ),
    );
  }

  final String id;
  final String name;
  final List<PackLanguage> languages;
  final List<PackScript> scripts;
  final List<AsrModelInfo> asrModels;
  final List<Prompt> prompts;

  List<String> get languageCodes => [for (final language in languages) language.code];

  String languageName(String code) => languages.where((language) => language.code == code).firstOrNull?.name ?? code;

  PackScript script(String code) => scripts.firstWhere((script) => script.code == code);
}

PackLanguage _language(_Reader reader) => PackLanguage(code: reader.string('code'), name: reader.string('name'));

PackScript _script(_Reader reader) => PackScript(
  code: reader.string('code'),
  name: reader.optionalString('name') ?? reader.string('code'),
  font: reader.optionalString('font'),
);

AsrModelInfo _asrModel(_Reader reader) => AsrModelInfo(
  id: reader.string('id'),
  languages: reader.strings('languages'),
  url: reader.string('url'),
  files: reader.list('files').map(_modelFile).toList(),
  licence: reader.string('licence'),
  sizeMegabytes: reader.integer('size_mb'),
);

final _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

ModelFile _modelFile(_Reader reader) {
  final bytes = reader.integer('bytes');
  if (bytes <= 0) {
    throw LanguagePackException('${reader.path}.bytes: expected a positive size');
  }
  final sha256 = reader.string('sha256');
  if (!_sha256Pattern.hasMatch(sha256)) {
    throw LanguagePackException('${reader.path}.sha256: expected 64 lower-case hex digits');
  }
  return ModelFile(name: reader.string('name'), bytes: bytes, sha256: sha256);
}

Prompt _prompt(_Reader reader) {
  final category = reader.string('category');
  return Prompt(
    id: reader.string('id'),
    category: PromptCategory.values.firstWhere(
      (value) => value.name == category,
      orElse: () => throw LanguagePackException('${reader.path}: unknown category "$category"'),
    ),
    english: reader.string('english'),
    text: reader.stringMap('text'),
  );
}

LanguagePack _validated(LanguagePack pack) {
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
  for (final model in pack.asrModels) {
    final unknown = model.languages.where((code) => !pack.languageCodes.contains(code));
    if (unknown.isNotEmpty) {
      throw LanguagePackException('Model ${model.id} names undeclared language ${unknown.first}');
    }
  }
  return pack;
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
}
