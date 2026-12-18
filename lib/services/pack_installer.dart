import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../data/installed_packs.dart';
import '../domain/join_code.dart';
import '../domain/language_pack.dart';

/// The most a `pack.json` may hold.
const packManifestLimit = 2 * 1024 * 1024;

/// A file of a pack that is larger or smaller than listed, or does not match its checksum.
class PackFileRefusedException implements Exception {
  PackFileRefusedException(this.path);

  /// The file's path in the pack.
  final String path;

  @override
  String toString() => 'The pack file $path is not the file the pack lists';
}

/// An answer other than the file, such as 404.
class PackUnavailableException implements Exception {
  PackUnavailableException(this.status);

  final int status;

  @override
  String toString() => 'The pack server answered $status';
}

/// A redirect, which is refused so that a pack comes only from the address given.
class PackMovedException implements Exception {
  @override
  String toString() => 'The pack address has moved';
}

/// A pack whose id is already installed and opens.
class PackAlreadyInstalledException implements Exception {
  PackAlreadyInstalledException(this.installed);

  final InstalledPack installed;

  @override
  String toString() => '${installed.pack.name} is already installed, from ${installed.source.host}';
}

/// A pack whose id is installed but does not open, from another address or from one that cannot be read,
/// so that only [PackInstaller.replace] may replace it.
class PackInstalledElsewhereException implements Exception {
  PackInstalledElsewhereException(this.pack);

  /// The pack offered in its place.
  final LanguagePack pack;

  @override
  String toString() => '${pack.name} is already installed, from another address';
}

/// A pack served in place of the one asked to be replaced.
class PackNotReplacedException implements Exception {
  PackNotReplacedException(this.pack);

  /// The pack served.
  final LanguagePack pack;

  @override
  String toString() => 'The address now serves ${pack.name}, not the language to replace';
}

/// Reads the address of a `pack.json` from text, failing with a [FormatException] unless it uses https.
///
/// [allowLocalServer] also accepts plain http to `localhost` and `127.0.0.1`, for development builds.
Uri parsePackAddress(String text, {bool allowLocalServer = false}) {
  final uri = Uri.tryParse(text.trim());
  if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
    throw const FormatException('Not a pack address');
  }
  final local = uri.scheme == 'http' && (uri.host == 'localhost' || uri.host == '127.0.0.1');
  if (uri.scheme != 'https' && !(allowLocalServer && local)) {
    throw const FormatException('A pack address must use https');
  }
  return uri;
}

/// The address of the pack published by the server [code] joins.
Uri packAddressOf(JoinCode code) => packAddressOn(code.server);

/// The address of the pack [server] publishes.
Uri packAddressOn(Uri server) => server.replace(path: '${server.path}/v1/pack/pack.json');

/// The id and name of a pack a server publishes.
typedef PublishedPack = ({String id, String name});

/// Downloads language packs into [packs], one directory per pack id.
class PackInstaller {
  PackInstaller(
    this.packs, {
    required this.library,
    this.allowLocalServer = false,
    this.silenceLimit = const Duration(seconds: 60),
  });

  final Directory packs;

  /// The names of the photos bundled with the app, which a pack may name.
  final Set<String> library;

  /// Whether plain http to this computer is allowed, for development builds.
  final bool allowLocalServer;

  /// How long a download may go without receiving anything before it is given up.
  final Duration silenceLimit;

  /// Installs the pack whose `pack.json` is at [packUrl], with every file it lists checked,
  /// keeping nothing of it on any failure.
  Future<InstalledPack> install(Uri packUrl) async {
    final address = parsePackAddress('$packUrl', allowLocalServer: allowLocalServer);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    try {
      final (:manifest, :pack) = await _fetchUninstalled(client, address);
      await _requireReplaceable(pack, address);
      final destination = Directory('${packs.path}/${pack.id}');
      // Only a copy that does not open is replaced. A screen holds the open pack in memory, so one whose files
      // broke after it opened keeps showing the old copy until the next start.
      await _download(client, address, manifest, pack, into: destination);
      return InstalledPack(pack: pack, source: address, directory: destination);
    } finally {
      client.close(force: true);
    }
  }

  /// Installs the pack at [packUrl] as [install] does, in place of the installed copy of [packId], which does not open,
  /// whatever address that came from, and drops any update downloaded for that copy.
  ///
  /// Fails with [PackNotReplacedException] when [packUrl] serves another pack. The copy is kept on any failure.
  Future<InstalledPack> replace(Uri packUrl, {required String packId}) async {
    final address = parsePackAddress('$packUrl', allowLocalServer: allowLocalServer);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    try {
      final (:manifest, :pack) = await _fetchUninstalled(client, address);
      if (pack.id != packId) throw PackNotReplacedException(pack);
      // An update for the copy would otherwise take the replacement's place at the next start.
      final update = Directory('${packs.path}/.next-${pack.id}');
      if (await update.exists()) await update.delete(recursive: true);
      final destination = Directory('${packs.path}/${pack.id}');
      await _download(client, address, manifest, pack, into: destination);
      return InstalledPack(pack: pack, source: address, directory: destination);
    } finally {
      client.close(force: true);
    }
  }

  /// Fetches and reads the `pack.json` at [address], failing with [PackAlreadyInstalledException] when its pack is
  /// installed and opens.
  Future<({List<int> manifest, LanguagePack pack})> _fetchUninstalled(HttpClient client, Uri address) async {
    final manifest = await _fetch(client, address, 'pack.json', limit: packManifestLimit, silenceLimit: silenceLimit);
    final pack = LanguagePack.parse(_decodeManifest(manifest));
    final existing = await _installed(pack.id);
    if (existing != null) throw PackAlreadyInstalledException(existing);
    return (manifest: manifest, pack: pack);
  }

  /// Downloads a version of [installed] other than its own from the address it came from into
  /// `.next-<id>`, beside it, for [applyPackUpdates] to put in its place at the next start.
  ///
  /// Returns the pack downloaded, or null when there is none to download: the server cannot be reached, answers
  /// with anything but the pack, redirects, or serves the same version, another pack or one in a newer format.
  /// Fails as [install] does when the pack served is refused.
  Future<LanguagePack?> update(InstalledPack installed) async {
    final address = parsePackAddress('${installed.source}', allowLocalServer: allowLocalServer);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    try {
      final manifest = await _fetch(client, address, 'pack.json', limit: packManifestLimit, silenceLimit: silenceLimit);
      final pack = LanguagePack.parse(_decodeManifest(manifest));
      if (pack.id != installed.pack.id || pack.version == installed.pack.version) return null;
      await _download(client, address, manifest, pack, into: Directory('${packs.path}/.next-${pack.id}'));
      return pack;
    } on PackFormatTooNewException {
      return null;
    } on PackMovedException {
      return null;
    } on PackUnavailableException {
      return null;
    } on TimeoutException {
      return null;
    } on IOException {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Checks every installed pack for an update in turn, as [update] does, and returns those downloaded.
  ///
  /// A pack whose check fails is left as it is, and the rest are still checked.
  Future<List<LanguagePack>> updateInstalled() async {
    final downloaded = <LanguagePack>[];
    for (final installed in await loadInstalledPacks(packs, library: library)) {
      try {
        final pack = await update(installed);
        if (pack != null) downloaded.add(pack);
      } on Exception {
        continue;
      }
    }
    return downloaded;
  }

  /// Downloads [pack], whose `pack.json` is [manifest], from [address] into a staging directory, checking every
  /// file, then renames it to [into], replacing what is there. Keeps nothing of it on any failure.
  Future<void> _download(
    HttpClient client,
    Uri address,
    List<int> manifest,
    LanguagePack pack, {
    required Directory into,
  }) async {
    pack.requireLibrary(library);
    final staging = Directory('${packs.path}/.staging-${_randomHex()}');
    await staging.create(recursive: true);
    try {
      await File('${staging.path}/pack.json').writeAsBytes(manifest, flush: true);
      for (final file in pack.files) {
        final bytes = await _fetch(
          client,
          address.resolve(file.path),
          file.path,
          limit: file.bytes,
          silenceLimit: silenceLimit,
        );
        if (bytes.length != file.bytes || sha256.convert(bytes).toString() != file.sha256) {
          throw PackFileRefusedException(file.path);
        }
        final target = File('${staging.path}/${file.path}');
        await target.parent.create(recursive: true);
        await target.writeAsBytes(bytes, flush: true);
      }
      await File('${staging.path}/$sourceFileName').writeAsString(jsonEncode({'url': '$address'}), flush: true);
      if (await into.exists()) await into.delete(recursive: true);
      await staging.rename(into.path);
    } finally {
      if (await staging.exists()) await staging.delete(recursive: true);
    }
  }

  /// The id and name of the pack whose `pack.json` is at [packUrl], fetched as [install] fetches it,
  /// or null when the server answers 404.
  ///
  /// Reads only the id and name, so that a pack of a newer format still names itself.
  Future<PublishedPack?> published(Uri packUrl) async {
    final address = parsePackAddress('$packUrl', allowLocalServer: allowLocalServer);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    try {
      final manifest = await _fetch(client, address, 'pack.json', limit: packManifestLimit, silenceLimit: silenceLimit);
      final Object? json;
      try {
        json = jsonDecode(_decodeManifest(manifest));
      } on FormatException {
        throw LanguagePackException('pack.json is not JSON');
      }
      if (json case {'id': final String id, 'name': final String name}) return (id: id, name: name);
      throw LanguagePackException('pack.json names no id and name');
    } on PackUnavailableException catch (unavailable) {
      if (unavailable.status == HttpStatus.notFound) return null;
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  /// The pack installed as [id] that opens, or null.
  Future<InstalledPack?> _installed(String id) async {
    final directory = Directory('${packs.path}/$id');
    if (!await directory.exists()) return null;
    try {
      return await openInstalledPack(directory, library: library);
    } on LanguagePackException {
      return null;
    } on IOException {
      return null;
    }
  }

  /// Throws [PackInstalledElsewhereException] unless [pack]'s id is not installed,
  /// or is installed from [address], which may replace it.
  Future<void> _requireReplaceable(LanguagePack pack, Uri address) async {
    final directory = Directory('${packs.path}/${pack.id}');
    if (!await directory.exists()) return;
    final Uri source;
    try {
      source = await readPackSource(directory);
    } on LanguagePackException {
      throw PackInstalledElsewhereException(pack);
    }
    if (source != address) throw PackInstalledElsewhereException(pack);
  }
}

/// Fetches [url], refusing a redirect and anything over [limit] bytes, which is reported as [path], and giving up
/// with a [TimeoutException] once nothing has arrived for [silenceLimit].
Future<List<int>> _fetch(
  HttpClient client,
  Uri url,
  String path, {
  required int limit,
  required Duration silenceLimit,
}) async {
  final request = await client.getUrl(url).timeout(silenceLimit);
  request.followRedirects = false;
  final response = await request.close().timeout(silenceLimit);
  if (response.isRedirect || (response.statusCode >= 300 && response.statusCode < 400)) {
    await response.drain<void>();
    throw PackMovedException();
  }
  if (response.statusCode != HttpStatus.ok) {
    await response.drain<void>();
    throw PackUnavailableException(response.statusCode);
  }
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in response.timeout(silenceLimit)) {
    bytes.add(chunk);
    if (bytes.length > limit) throw PackFileRefusedException(path);
  }
  return bytes.takeBytes();
}

/// The text of a `pack.json`, which must be valid UTF-8 to open once installed.
String _decodeManifest(List<int> manifest) {
  try {
    return utf8.decode(manifest);
  } on FormatException {
    throw LanguagePackException('pack.json is not valid UTF-8');
  }
}

String _randomHex() {
  final random = Random.secure();
  return [for (var index = 0; index < 8; index++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
}
