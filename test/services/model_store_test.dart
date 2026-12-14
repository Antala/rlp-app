import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/services/model_store.dart';

/// Serves [files] by name and honours `Range: bytes=N-`, recording the
/// ranges and `If-Range` validators asked for.
class FileServer {
  FileServer._(this._server, this.files);

  final HttpServer _server;
  final Map<String, Uint8List> files;
  final ranges = <String?>[];
  final ifRanges = <String?>[];

  /// Sends no Content-Length, as a chunked response does.
  var chunked = false;

  static Future<FileServer> start(Map<String, Uint8List> files) async {
    final server = FileServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0), files);
    server._server.listen(server._handle);
    return server;
  }

  String get url => 'http://127.0.0.1:${_server.port}/model';

  void _handle(HttpRequest request) {
    final bytes = files[request.uri.pathSegments.last];
    if (bytes == null) {
      request.response
        ..statusCode = HttpStatus.notFound
        ..close();
      return;
    }
    final range = request.headers.value(HttpHeaders.rangeHeader);
    ranges.add(range);
    ifRanges.add(request.headers.value(HttpHeaders.ifRangeHeader));
    final start = range == null ? 0 : int.parse(range.substring(6, range.length - 1));
    final response = request.response..headers.set(HttpHeaders.etagHeader, '"${sha256.convert(bytes)}"');
    if (start >= bytes.length) {
      response
        ..statusCode = HttpStatus.requestedRangeNotSatisfiable
        ..close();
      return;
    }
    response
      ..statusCode = range == null ? HttpStatus.ok : HttpStatus.partialContent
      ..contentLength = chunked ? -1 : bytes.length - start
      ..add(bytes.sublist(start))
      ..close();
  }

  Future<void> stop() => _server.close(force: true);
}

void main() {
  late Directory root;
  late FileServer server;
  late ModelStore store;
  final model = Uint8List.fromList(List.generate(200000, (index) => index % 251));
  final tokens = Uint8List.fromList('a 0\nb 1\n'.codeUnits);

  ModelFile describe(String name, Uint8List bytes) =>
      ModelFile(name: name, bytes: bytes.length, sha256: sha256.convert(bytes).toString());

  AsrModelInfo info() => AsrModelInfo(
    id: 'test-model',
    languages: const ['kyu'],
    url: server.url,
    files: [describe('model.int8.onnx', model), describe('tokens.txt', tokens)],
    licence: 'Apache-2.0',
    sizeMegabytes: 1,
  );

  File partialOf(String name) => File('${store.pathOf(info(), name)}.part');

  Directory modelDirectory() => store.directoryFor(info())..createSync(recursive: true);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('models');
    server = await FileServer.start({'model.int8.onnx': model, 'tokens.txt': tokens});
    store = ModelStore(root);
  });

  tearDown(() async {
    await server.stop();
    await root.delete(recursive: true);
  });

  test('is not installed before download', () {
    expect(store.isInstalled(info()), isFalse);
  });

  test('downloads every file and reports progress', () async {
    final progress = await store.download(info()).toList();

    expect(store.isInstalled(info()), isTrue);
    expect(File(store.pathOf(info(), 'model.int8.onnx')).readAsBytesSync(), model);
    expect(progress.last.receivedBytes, model.length + tokens.length);
  });

  test('resumes a partial download from where it stopped', () async {
    modelDirectory();
    partialOf('model.int8.onnx').writeAsBytesSync(model.sublist(0, 1200));

    await store.download(info()).drain<void>();

    expect(server.ranges.first, 'bytes=1200-');
    expect(File(store.pathOf(info(), 'model.int8.onnx')).readAsBytesSync(), model);
  });

  test('deletes a download that does not match its checksum and stays uninstalled', () async {
    server.files['tokens.txt'] = Uint8List.fromList('a 0\nc 1\n'.codeUnits);

    await expectLater(store.download(info()).drain<void>(), throwsA(isA<ModelFileException>()));

    expect(store.isInstalled(info()), isFalse);
    expect(partialOf('tokens.txt').existsSync(), isFalse);
    expect(File(store.pathOf(info(), 'tokens.txt')).existsSync(), isFalse);
  });

  test('installs a complete partial file the server answers with 416', () async {
    modelDirectory();
    partialOf('model.int8.onnx').writeAsBytesSync(model);

    await store.download(info()).drain<void>();

    expect(server.ranges.first, 'bytes=${model.length}-');
    expect(store.isInstalled(info()), isTrue);
    expect(File(store.pathOf(info(), 'model.int8.onnx')).readAsBytesSync(), model);
  });

  test('starts again when a partial file is longer than the model', () async {
    modelDirectory();
    partialOf('model.int8.onnx').writeAsBytesSync([...model, 1, 2, 3]);

    await store.download(info()).drain<void>();

    expect(server.ranges.take(2), ['bytes=${model.length + 3}-', null]);
    expect(File(store.pathOf(info(), 'model.int8.onnx')).readAsBytesSync(), model);
  });

  test('knows the total when the server sends no length', () async {
    server.chunked = true;

    final progress = await store.download(info()).toList();

    final total = model.length + tokens.length;
    expect(progress.every((step) => step.totalBytes == total), isTrue);
    expect(progress.every((step) => step.fraction! <= 1), isTrue);
    expect(progress.last.fraction, 1);
  });

  test('resumes only if the file is unchanged, by sending its ETag in If-Range', () async {
    await store.download(info()).first;
    expect(store.isInstalled(info()), isFalse);

    await store.download(info()).drain<void>();

    expect(server.ranges[1], startsWith('bytes='));
    expect(server.ifRanges[1], '"${sha256.convert(model)}"');
    expect(File(store.pathOf(info(), 'model.int8.onnx')).readAsBytesSync(), model);
  });

  test('knows when partial files are left and removes them', () async {
    expect(store.hasPartialFiles(info()), isFalse);
    modelDirectory();
    partialOf('model.int8.onnx').writeAsBytesSync(model.sublist(0, 10));
    expect(store.hasPartialFiles(info()), isTrue);

    await store.remove(info());

    expect(store.hasPartialFiles(info()), isFalse);
  });

  test('fails on a server error and stays uninstalled', () async {
    server.files.remove('tokens.txt');
    await expectLater(store.download(info()).drain<void>(), throwsA(isA<HttpException>()));
    expect(store.isInstalled(info()), isFalse);
  });

  test('imports the model files from local copies', () async {
    final source = await Directory.systemTemp.createTemp('source');
    final copies = [
      File('${source.path}/model.int8.onnx')..writeAsBytesSync(model),
      File('${source.path}/tokens.txt')..writeAsBytesSync(tokens),
    ];

    await store.importFiles(info(), copies);

    expect(store.isInstalled(info()), isTrue);
    await source.delete(recursive: true);
  });

  test('refuses an import that does not match its checksum', () async {
    final source = await Directory.systemTemp.createTemp('source');
    final copies = [
      File('${source.path}/model.int8.onnx')..writeAsBytesSync(model.sublist(1)),
      File('${source.path}/tokens.txt')..writeAsBytesSync(tokens),
    ];

    await expectLater(store.importFiles(info(), copies), throwsA(isA<ModelFileException>()));

    expect(File(store.pathOf(info(), 'model.int8.onnx')).existsSync(), isFalse);
    expect(store.hasPartialFiles(info()), isFalse);
    await source.delete(recursive: true);
  });

  test('refuses an import missing a file', () async {
    final source = await Directory.systemTemp.createTemp('source');
    final copies = [File('${source.path}/tokens.txt')..writeAsBytesSync(tokens)];

    await expectLater(store.importFiles(info(), copies), throwsArgumentError);
    expect(store.isInstalled(info()), isFalse);
    await source.delete(recursive: true);
  });

  test('removes an installed model', () async {
    await store.download(info()).drain<void>();
    await store.remove(info());
    expect(store.isInstalled(info()), isFalse);
  });
}
