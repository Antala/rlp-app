import 'dart:io';

import 'package:crypto/crypto.dart';

import '../domain/language_pack.dart';

class DownloadProgress {
  const DownloadProgress({required this.receivedBytes, required this.totalBytes});

  final int receivedBytes;

  /// Null until every file's size is known.
  final int? totalBytes;

  double? get fraction => totalBytes == null || totalBytes == 0 ? null : receivedBytes / totalBytes!;
}

/// A model file whose size or checksum differs from the one its pack declares.
class ModelFileException implements Exception {
  ModelFileException(this.message);

  final String message;

  @override
  String toString() => 'ModelFileException: $message';
}

/// Keeps speech models in app storage, fetched on demand or imported from
/// local files so a phone can be set up with no network.
class ModelStore {
  ModelStore(this.root);

  final Directory root;

  Directory directoryFor(AsrModelInfo model) => Directory('${root.path}/${model.id}');

  String pathOf(AsrModelInfo model, String file) => '${directoryFor(model).path}/$file';

  bool isInstalled(AsrModelInfo model) => model.files.every((file) => File(pathOf(model, file.name)).existsSync());

  /// Whether an interrupted download or import has left files behind.
  bool hasPartialFiles(AsrModelInfo model) =>
      model.files.any((file) => _partialOf(model, file).existsSync() || _validatorOf(model, file).existsSync());

  /// Downloads each missing file, continuing any partial file from where it
  /// stopped, and installs it only once its size and checksum match.
  ///
  /// Fails with [ModelFileException], deleting the download, when a file does
  /// not match.
  Stream<DownloadProgress> download(AsrModelInfo model, {HttpClient? client}) async* {
    final http = client ?? HttpClient();
    await directoryFor(model).create(recursive: true);
    final received = <String, int>{for (final file in model.files) file.name: _sizeOf(File(pathOf(model, file.name)))};
    DownloadProgress progress() => DownloadProgress(receivedBytes: _sum(received.values), totalBytes: model.totalBytes);
    try {
      for (final file in model.files) {
        if (File(pathOf(model, file.name)).existsSync()) continue;
        await for (final bytes in _fetch(http, model, file)) {
          received[file.name] = bytes;
          yield progress();
        }
      }
      yield progress();
    } finally {
      if (client == null) {
        http.close();
      }
    }
  }

  /// Fetches [file] into its partial file and installs it, reporting the bytes held so far.
  Stream<int> _fetch(HttpClient http, AsrModelInfo model, ModelFile file) async* {
    final partial = _partialOf(model, file);
    final validator = _validatorOf(model, file);
    final resumeFrom = _sizeOf(partial);
    final request = await http.getUrl(Uri.parse('${model.url}/${file.name}'));
    if (resumeFrom > 0) {
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=$resumeFrom-');
      if (validator.existsSync()) {
        request.headers.set(HttpHeaders.ifRangeHeader, validator.readAsStringSync());
      }
    }
    final response = await request.close();

    if (response.statusCode == HttpStatus.requestedRangeNotSatisfiable && resumeFrom > 0) {
      await response.drain<void>();
      // The partial file is at least as long as the server's copy, so it is
      // either complete or not the file at all.
      if (await _matches(partial, file)) {
        await _install(model, file);
        yield file.bytes;
        return;
      }
      await _deletePartial(model, file);
      yield* _fetch(http, model, file);
      return;
    }

    final resumed = response.statusCode == HttpStatus.partialContent;
    if (response.statusCode != HttpStatus.ok && !resumed) {
      await response.drain<void>();
      throw HttpException('HTTP ${response.statusCode} for ${file.name}');
    }
    if (!resumed) {
      await _saveValidator(validator, response.headers);
    }
    var held = resumed ? resumeFrom : 0;
    final sink = partial.openWrite(mode: resumed ? FileMode.append : FileMode.write);
    try {
      await for (final chunk in response) {
        sink.add(chunk);
        held += chunk.length;
        if (held > file.bytes) break;
        yield held;
      }
    } finally {
      await sink.close();
    }
    await _installIfMatching(model, file);
  }

  /// Copies the model's files from [sources], matched by file name.
  ///
  /// Fails with [ModelFileException], installing nothing of that file, when a
  /// copy does not match.
  Future<void> importFiles(AsrModelInfo model, List<File> sources) async {
    final byName = {for (final source in sources) source.uri.pathSegments.last: source};
    final missing = model.files.map((file) => file.name).where((name) => !byName.containsKey(name));
    if (missing.isNotEmpty) {
      throw ArgumentError('Missing ${missing.join(', ')}');
    }
    await directoryFor(model).create(recursive: true);
    for (final file in model.files) {
      await byName[file.name]!.copy(_partialOf(model, file).path);
      await _installIfMatching(model, file);
    }
  }

  /// Deletes the model's files, installed or partial.
  Future<void> remove(AsrModelInfo model) async {
    final directory = directoryFor(model);
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }

  Future<void> _installIfMatching(AsrModelInfo model, ModelFile file) async {
    if (!await _matches(_partialOf(model, file), file)) {
      await _deletePartial(model, file);
      throw ModelFileException('${file.name} does not match its expected size and checksum');
    }
    await _install(model, file);
  }

  Future<void> _install(AsrModelInfo model, ModelFile file) async {
    await _partialOf(model, file).rename(pathOf(model, file.name));
    await _deleteIfPresent(_validatorOf(model, file));
  }

  Future<void> _deletePartial(AsrModelInfo model, ModelFile file) async {
    await _deleteIfPresent(_partialOf(model, file));
    await _deleteIfPresent(_validatorOf(model, file));
  }

  File _partialOf(AsrModelInfo model, ModelFile file) => File('${pathOf(model, file.name)}.part');

  /// Holds the server's ETag or Last-Modified for the partial file, sent as
  /// If-Range so a changed file is fetched afresh instead of appended to.
  File _validatorOf(AsrModelInfo model, ModelFile file) => File('${pathOf(model, file.name)}.part.validator');
}

/// Whether [candidate] has exactly the size and checksum of [file].
Future<bool> _matches(File candidate, ModelFile file) async {
  if (!candidate.existsSync() || candidate.lengthSync() != file.bytes) {
    return false;
  }
  final digest = await sha256.bind(candidate.openRead()).first;
  return digest.toString() == file.sha256;
}

/// Keeps a strong ETag, or failing that Last-Modified, as If-Range accepts no weak ETag.
Future<void> _saveValidator(File validator, HttpHeaders headers) async {
  final etag = headers.value(HttpHeaders.etagHeader);
  final value = etag != null && !etag.startsWith('W/') ? etag : headers.value(HttpHeaders.lastModifiedHeader);
  if (value == null) {
    await _deleteIfPresent(validator);
    return;
  }
  await validator.writeAsString(value, flush: true);
}

Future<void> _deleteIfPresent(File file) async {
  if (await file.exists()) {
    await file.delete();
  }
}

int _sizeOf(File file) => file.existsSync() ? file.lengthSync() : 0;

int _sum(Iterable<int> values) => values.fold(0, (total, value) => total + value);
