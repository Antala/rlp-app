import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/services/model_store.dart';

/// Serves [files] by name and honours `Range: bytes=N-`, recording the ranges asked for.
class FileServer {
  FileServer._(this._server, this.files);

  final HttpServer _server;
  final Map<String, Uint8List> files;
  final ranges = <String?>[];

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
    final start = range == null ? 0 : int.parse(range.substring(6, range.length - 1));
    request.response
      ..statusCode = range == null ? HttpStatus.ok : HttpStatus.partialContent
      ..contentLength = bytes.length - start
      ..add(bytes.sublist(start))
      ..close();
  }

  Future<void> stop() => _server.close(force: true);
}

void main() {
  late Directory root;
  late FileServer server;
  late ModelStore store;
  final model = Uint8List.fromList(List.generate(5000, (index) => index % 251));
  final tokens = Uint8List.fromList('a 0\nb 1\n'.codeUnits);

  AsrModelInfo info() => AsrModelInfo(
    id: 'test-model',
    languages: const ['kyu'],
    url: server.url,
    files: const ['model.int8.onnx', 'tokens.txt'],
    licence: 'Apache-2.0',
    sizeMegabytes: 1,
  );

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
    final directory = store.directoryFor(info())..createSync(recursive: true);
    File('${directory.path}/model.int8.onnx.part').writeAsBytesSync(model.sublist(0, 1200));

    await store.download(info()).drain<void>();

    expect(server.ranges.first, 'bytes=1200-');
    expect(File(store.pathOf(info(), 'model.int8.onnx')).readAsBytesSync(), model);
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
