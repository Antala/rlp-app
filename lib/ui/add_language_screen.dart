import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_zxing/scanner.dart';

import '../data/backend_link.dart';
import '../data/installed_packs.dart';
import '../domain/join_code.dart';
import '../domain/language_pack.dart';
import '../services/pack_installer.dart';
import 'common.dart';

/// Installs a language from a pack link or a server's join code, scanned or pasted.
///
/// A join code installs the server's own pack, then joins that server under it.
class AddLanguageScreen extends StatefulWidget {
  const AddLanguageScreen({
    super.key,
    required this.installer,
    required this.join,
    required this.open,
    required this.joinedServer,
  });

  final PackInstaller installer;

  /// Joins the server [code] names under [packId], failing as [BackendLink.join] does.
  final Future<void> Function(String packId, JoinCode code) join;

  /// Opens the pack installed or joined.
  final Future<void> Function(String packId) open;

  /// The server [packId] has joined, or null when it has joined none.
  final Future<Uri?> Function(String packId) joinedServer;

  @override
  State<AddLanguageScreen> createState() => _AddLanguageScreenState();
}

class _AddLanguageScreenState extends State<AddLanguageScreen> {
  final _text = TextEditingController();

  /// Whether an install, join or open is under way, so nothing else may start.
  var _busy = false;

  /// Whether the network is in use, as opposed to waiting on the person.
  var _fetching = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final barcode = await scanBarcode(
      context,
      formats: {BarcodeFormat.qrCode},
      template: const ScannerTemplate.minimal(photoButton: false, switchCameraButton: false),
    );
    if (barcode == null || !mounted) return;
    await _add(barcode.text);
  }

  /// Installs what [text] points to, joining its server when it is a join code, then opens it.
  Future<void> _add(String text) async {
    final strings = context.strings;
    final code = _joinCodeIn(text);
    final Uri address;
    try {
      address = code == null ? parsePackAddress(text, allowLocalServer: kDebugMode) : packAddressOf(code);
    } on FormatException {
      context.showMessage(strings.addLanguageNotUnderstood);
      return;
    }
    setState(() => _busy = true);
    try {
      final packId = await _install(address, joining: code != null, fetch: () => widget.installer.install(address));
      if (packId == null || !mounted) return;
      if (code != null && !await _join(packId, code)) return;
      await _whileFetching(() => widget.open(packId));
    } on Object catch (error) {
      if (mounted) context.showMessage(strings.packSwitchFailed('$error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Runs [work] with the progress bar showing.
  Future<T> _whileFetching<T>(Future<T> Function() work) async {
    setState(() => _fetching = true);
    try {
      return await work();
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  /// Installs the pack at [address] with [fetch], showing the progress bar, and returns its id, or says why not
  /// and returns null.
  ///
  /// When [joining], a pack already installed from [address] is used as it is.
  Future<String?> _install(
    Uri address, {
    required bool joining,
    required Future<InstalledPack> Function() fetch,
  }) async {
    final strings = context.strings;
    try {
      return (await _whileFetching(fetch)).pack.id;
    } on PackAlreadyInstalledException catch (already) {
      final installed = already.installed;
      if (joining && installed.source == address) return installed.pack.id;
      _say(strings.addLanguageAlreadyInstalled(installed.pack.name, installed.source.host));
    } on PackInstalledElsewhereException catch (elsewhere) {
      final name = elsewhere.pack.name;
      // TODO(#78): the community decides whether a language that has joined no server, or another address than
      // its server's, may replace a copy whose speakers heard another consent explanation.
      final server = await widget.joinedServer(elsewhere.pack.id);
      if (server == null) {
        _say(strings.addLanguageReplaceNotJoined(name));
      } else if (packAddressOn(server) != address) {
        _say(strings.addLanguageReplaceOnlyFrom(name, server.host));
      } else if (await _confirmReplace(name, address)) {
        return _install(
          address,
          joining: joining,
          fetch: () => widget.installer.replace(address, packId: elsewhere.pack.id),
        );
      }
    } on PackNotReplacedException catch (other) {
      _say(strings.addLanguageNotReplaced(address.host, other.pack.name));
    } on PackFormatTooNewException {
      _say(strings.addLanguageTooNew);
    } on LanguagePackException catch (invalid) {
      _say(strings.addLanguageInvalid(invalid.message));
    } on PackFileRefusedException {
      _say(strings.addLanguageRefused);
    } on PackMovedException {
      _say(strings.addLanguageMoved);
    } on PackUnavailableException catch (unavailable) {
      _say(
        joining && unavailable.status == HttpStatus.notFound
            ? strings.addLanguageNoPack
            : strings.addLanguageUnreachable,
      );
    } on IOException {
      _say(strings.addLanguageUnreachable);
    } on TimeoutException {
      _say(strings.addLanguageUnreachable);
    }
    return null;
  }

  /// Asks whether to replace the installed copy of [language], which does not open, with the one at [address].
  Future<bool> _confirmReplace(String language, Uri address) async {
    if (!mounted) return false;
    final strings = context.strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.addLanguageReplaceTitle(language)),
        content: Text(strings.addLanguageReplaceBody(language, address.host)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(strings.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(strings.addLanguageReplace)),
        ],
      ),
    );
    return confirmed == true;
  }

  /// Joins the server [code] names under [packId] once confirmed, returning whether to open the pack: when it joined,
  /// or when it had already joined a server, which is left from Settings, Server.
  Future<bool> _join(String packId, JoinCode code) async {
    if (await widget.joinedServer(packId) == code.server) return true;
    if (!mounted) return false;
    final strings = context.strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.serverJoinTitle(code.server.host)),
        content: Text(strings.serverJoinBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(strings.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(strings.serverJoin)),
        ],
      ),
    );
    if (confirmed != true) return false;
    try {
      await _whileFetching(() => widget.join(packId, code));
      return true;
    } on JoinRefusedException {
      _say(strings.serverRefused);
    } on AlreadyJoinedException catch (joined) {
      _say(strings.addLanguageAlreadyJoined(joined.server.host));
      return true;
    } on IOException {
      _say(strings.serverUnreachable);
    } on FormatException {
      _say(strings.serverNotUnderstood);
    }
    return false;
  }

  void _say(String message) {
    if (mounted) context.showMessage(message);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return Scaffold(
      appBar: AppBar(title: Text(strings.addLanguageTitle)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(strings.addLanguageBody, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 24),
          if (_fetching) const LinearProgressIndicator(),
          FilledButton.icon(
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(strings.serverScan),
            onPressed: _busy ? null : _scan,
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _text,
            maxLines: 4,
            minLines: 2,
            decoration: InputDecoration(hintText: strings.addLanguagePasteHint, border: const OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: _busy ? null : () => _add(_text.text), child: Text(strings.addLanguageAdd)),
        ],
      ),
    );
  }
}

/// The join code [text] holds, or null when it holds none.
JoinCode? _joinCodeIn(String text) {
  try {
    return JoinCode.parse(text, allowLocalServer: kDebugMode);
  } on FormatException {
    return null;
  }
}
