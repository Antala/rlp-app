import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:rlp_app/data/backend_link.dart';
import 'package:rlp_app/data/installed_packs.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/domain/join_code.dart';
import 'package:rlp_app/services/clip_player.dart';
import 'package:rlp_app/services/clip_recorder.dart';
import 'package:rlp_app/services/file_sharer.dart';
import 'package:rlp_app/services/pack_installer.dart';

import 'packs.dart';
import 'wav_fixture.dart';

/// Records a second and a half of silence instead of using the microphone,
/// creating the file on start as the real recorder does.
class SilentRecorder implements ClipRecorder {
  /// When set, starting waits for it, as a real microphone takes time to open.
  Completer<void>? startGate;
  String? _path;

  bool get isRecording => _path != null;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> start(String path) async {
    await startGate?.future;
    File(path).writeAsBytesSync(silentWav(seconds: 0));
    _path = path;
  }

  @override
  Future<String?> stop() async {
    final path = _path;
    if (path == null) return null;
    File(path).writeAsBytesSync(silentWav(seconds: 1.5));
    _path = null;
    return path;
  }

  @override
  Future<void> cancel() async {
    final path = _path;
    _path = null;
    if (path != null && File(path).existsSync()) {
      File(path).deleteSync();
    }
  }

  /// Whether [dispose] has been called.
  var disposed = false;

  @override
  Future<void> dispose() async => disposed = true;
}

/// Copies each shared file into `share_plus/` beside the scratch folders, as
/// share_plus does on Android, and remembers what it was given.
class CopyingSharer implements FileSharer {
  CopyingSharer(this.temporary);

  final Directory temporary;
  final shared = <String>[];

  @override
  Future<void> share(File file, {required String mimeType, Rect? origin}) async {
    shared.add(file.path);
    final copies = Directory('${temporary.path}/share_plus')..createSync(recursive: true);
    file.copySync('${copies.path}/${file.uri.pathSegments.last}');
  }
}

/// Keeps secrets in memory instead of the Keychain or Keystore.
class MemorySecretStore implements SecretStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// A recorder that cannot be released.
class StuckRecorder extends SilentRecorder {
  @override
  Future<void> dispose() async => throw const FileSystemException('busy');
}

/// A player that only records being released.
class ReleasedPlayer implements ClipPlayer {
  var released = false;

  @override
  Future<void> dispose() async => released = true;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A link that joins any code it is given, or fails with [joinError], without
/// a server.
class FakeBackendLink implements BackendLink {
  final joined = <JoinCode>[];
  Object? joinError;
  var left = 0;
  var disposed = false;

  /// Whether leaving reaches the server.
  var reachable = true;

  @override
  final status = ValueNotifier(LinkStatus.notJoined);

  @override
  Uri? server;

  @override
  DeviceCredentials? get credentials =>
      status.value == LinkStatus.joined ? (server: server!, token: 'rlpd_${'A' * 43}') : null;

  @override
  Future<void> join(JoinCode code, {HttpClient? client, Duration timeout = const Duration(seconds: 60)}) async {
    final error = joinError;
    if (error != null) throw error;
    if (status.value == LinkStatus.joined) throw AlreadyJoinedException(server!);
    joined.add(code);
    server = code.server;
    status.value = LinkStatus.joined;
  }

  @override
  Future<void> markRevoked() async => status.value = LinkStatus.revoked;

  @override
  void dispose() => disposed = true;

  @override
  Future<bool> leave({HttpClient? client}) async {
    left++;
    server = null;
    status.value = LinkStatus.notJoined;
    return reachable;
  }
}

/// Installs the Karenni pack from its source directory for any address, or fails with [error], without a server.
class FakePackInstaller implements PackInstaller {
  final requested = <Uri>[];
  Object? error;

  /// The pack every server publishes, or null for none, as when a server answers 404.
  PublishedPack? publishedPack;

  /// Thrown in place of answering which pack a server publishes.
  Object? publishedError;

  /// Every address asked which pack it publishes.
  final asked = <Uri>[];

  @override
  Future<PublishedPack?> published(Uri packUrl) async {
    asked.add(packUrl);
    final error = publishedError;
    if (error != null) throw error;
    return publishedPack;
  }

  /// How many times every installed pack was checked for an update.
  var updateChecks = 0;

  /// Thrown in place of checking for updates.
  Object? updateError;

  @override
  Future<List<LanguagePack>> updateInstalled() async {
    updateChecks++;
    final error = updateError;
    if (error != null) throw error;
    return const [];
  }

  @override
  Future<InstalledPack> install(Uri packUrl) async {
    requested.add(packUrl);
    final error = this.error;
    if (error != null) throw error;
    return InstalledPack(pack: karenniPack(), source: packUrl, directory: karenniDirectory);
  }

  /// Every address a pack was replaced from.
  final replaced = <Uri>[];

  /// Thrown in place of replacing a pack.
  Object? replaceError;

  @override
  Future<InstalledPack> replace(Uri packUrl, {required String packId}) async {
    replaced.add(packUrl);
    final error = replaceError;
    if (error != null) throw error;
    return InstalledPack(pack: karenniPack(), source: packUrl, directory: karenniDirectory);
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A player that only records the paths it is asked to play.
class PathPlayer implements ClipPlayer {
  final played = <String>[];

  @override
  Future<void> play(String path) async => played.add(path);

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A player whose clip plays until it is stopped or [finish] ends it, and
/// which records the paths it is asked to play.
class HeldPlayer implements ClipPlayer {
  final played = <String>[];
  Completer<void>? _clip;

  bool get isPlaying => _clip != null;

  @override
  Future<void> play(String path) {
    _end();
    played.add(path);
    return (_clip = Completer<void>()).future;
  }

  /// Ends the clip as if it had played to the end.
  void finish() => _end();

  @override
  Future<void> stop() async => _end();

  void _end() {
    _clip?.complete();
    _clip = null;
  }

  @override
  Future<void> dispose() async {}

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
