import 'dart:io';

import '../domain/language_pack.dart';

class DownloadProgress {
  const DownloadProgress({required this.receivedBytes, required this.totalBytes});

  final int receivedBytes;

  /// Null until every file's size is known.
  final int? totalBytes;

  double? get fraction => totalBytes == null || totalBytes == 0 ? null : receivedBytes / totalBytes!;
}

/// Keeps speech models in app storage, fetched on demand or imported from
/// local files so a phone can be set up with no network.
class ModelStore {
  ModelStore(this.root);

  final Directory root;

  Directory directoryFor(AsrModelInfo model) => Directory('${root.path}/${model.id}');

  String pathOf(AsrModelInfo model, String file) => '${directoryFor(model).path}/$file';

  bool isInstalled(AsrModelInfo model) => model.files.every((file) => File(pathOf(model, file)).existsSync());

  /// Downloads each missing file, continuing any partial file from where it stopped.
  Stream<DownloadProgress> download(AsrModelInfo model, {HttpClient? client}) async* {
    final http = client ?? HttpClient();
    await directoryFor(model).create(recursive: true);
    try {
      final totals = <String, int>{};
      final received = <String, int>{for (final file in model.files) file: _sizeOf(File(pathOf(model, file)))};
      for (final file in model.files) {
        final finished = File(pathOf(model, file));
        if (finished.existsSync()) {
          totals[file] = received[file]!;
          continue;
        }
        final partial = File('${finished.path}.part');
        final request = await http.getUrl(Uri.parse('${model.url}/$file'));
        final resumeFrom = _sizeOf(partial);
        if (resumeFrom > 0) {
          request.headers.set(HttpHeaders.rangeHeader, 'bytes=$resumeFrom-');
        }
        final response = await request.close();
        final resumed = response.statusCode == HttpStatus.partialContent;
        if (response.statusCode != HttpStatus.ok && !resumed) {
          await response.drain<void>();
          throw HttpException('HTTP ${response.statusCode} for $file');
        }
        final startAt = resumed ? resumeFrom : 0;
        totals[file] = startAt + response.contentLength;
        received[file] = startAt;
        final sink = partial.openWrite(mode: resumed ? FileMode.append : FileMode.write);
        try {
          await for (final chunk in response) {
            sink.add(chunk);
            received[file] = received[file]! + chunk.length;
            yield DownloadProgress(
              receivedBytes: _sum(received.values),
              totalBytes: totals.length == model.files.length ? _sum(totals.values) : null,
            );
          }
        } finally {
          await sink.close();
        }
        await partial.rename(finished.path);
      }
      yield DownloadProgress(receivedBytes: _sum(received.values), totalBytes: _sum(totals.values));
    } finally {
      if (client == null) {
        http.close();
      }
    }
  }

  /// Copies the model's files from [sources], matched by file name.
  Future<void> importFiles(AsrModelInfo model, List<File> sources) async {
    final byName = {for (final source in sources) source.uri.pathSegments.last: source};
    final missing = model.files.where((file) => !byName.containsKey(file));
    if (missing.isNotEmpty) {
      throw ArgumentError('Missing ${missing.join(', ')}');
    }
    await directoryFor(model).create(recursive: true);
    for (final file in model.files) {
      final partial = File('${pathOf(model, file)}.part');
      await byName[file]!.copy(partial.path);
      await partial.rename(pathOf(model, file));
    }
  }

  Future<void> remove(AsrModelInfo model) async {
    final directory = directoryFor(model);
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }
}

int _sizeOf(File file) => file.existsSync() ? file.lengthSync() : 0;

int _sum(Iterable<int> values) => values.fold(0, (total, value) => total + value);
