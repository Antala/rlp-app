import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_zxing/scanner.dart';

import '../data/backend_link.dart';
import '../domain/join_code.dart';
import '../domain/language_pack.dart';
import '../services/pack_installer.dart';
import 'common.dart';

/// Joins, shows and leaves the backend this phone uploads to.
class ServerSection extends StatefulWidget {
  const ServerSection({super.key});

  @override
  State<ServerSection> createState() => _ServerSectionState();
}

class _ServerSectionState extends State<ServerSection> {
  var _joining = false;

  BackendLink get _link => context.services.link;

  Future<void> _scan() async {
    final strings = context.strings;
    final barcode = await scanBarcode(
      context,
      formats: {BarcodeFormat.qrCode},
      template: const ScannerTemplate.minimal(photoButton: false, switchCameraButton: false),
    );
    if (barcode == null || !mounted) return;
    final JoinCode code;
    try {
      code = JoinCode.parse(barcode.text, allowLocalServer: kDebugMode);
    } on FormatException {
      context.showMessage(strings.serverBadCode);
      return;
    }
    await _join(code);
  }

  Future<void> _paste() async {
    final code = await showDialog<JoinCode>(context: context, builder: (context) => const _PasteDialog());
    if (code == null || !mounted) return;
    await _join(code);
  }

  Future<void> _join(JoinCode code) async {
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
    if (confirmed != true || !mounted) return;
    setState(() => _joining = true);
    try {
      if (!await _publishesOpenPack(code)) return;
      await _link.join(code);
    } on JoinRefusedException {
      if (mounted) context.showMessage(strings.serverRefused);
    } on IOException {
      if (mounted) context.showMessage(strings.serverUnreachable);
    } on TimeoutException {
      if (mounted) context.showMessage(strings.serverUnreachable);
    } on PackUnavailableException {
      if (mounted) context.showMessage(strings.serverUnreachable);
    } on FormatException {
      if (mounted) context.showMessage(strings.serverNotUnderstood);
    } on LanguagePackException {
      if (mounted) context.showMessage(strings.serverNotUnderstood);
    } on PackMovedException {
      if (mounted) context.showMessage(strings.serverNotUnderstood);
    } on PackFileRefusedException {
      if (mounted) context.showMessage(strings.serverNotUnderstood);
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  /// Whether the server [code] names publishes the open pack, or no pack, saying why not when it publishes another,
  /// so that recordings never upload to another language's server. A server whose pack fails its check publishes
  /// none, so it can be joined then.
  Future<bool> _publishesOpenPack(JoinCode code) async {
    final services = context.services;
    final strings = context.strings;
    final published = await services.installer.published(packAddressOf(code));
    if (published == null || published.id == services.pack.id) return true;
    if (mounted) context.showMessage(strings.serverOtherLanguage(published.name, services.pack.name));
    return false;
  }

  Future<void> _leave(Uri server) async {
    final strings = context.strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.serverLeaveTitle(server.host)),
        content: Text(strings.serverLeaveBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(strings.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(strings.serverLeave)),
        ],
      ),
    );
    if (confirmed != true) return;
    final serverConfirmed = await _link.leave();
    if (serverConfirmed || !mounted) return;
    context.showMessage(strings.serverLeftUnconfirmed);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return ValueListenableBuilder(
      valueListenable: _link.status,
      builder: (context, status, _) {
        final server = _link.server;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(strings.serverHeading, style: Theme.of(context).textTheme.titleMedium),
            Text(switch (status) {
              LinkStatus.notJoined => strings.serverNotJoined,
              LinkStatus.joined => strings.serverJoined(server!.host),
              LinkStatus.revoked => strings.serverRevoked(server!.host),
            }),
            if (_joining) const LinearProgressIndicator(),
            if (status == LinkStatus.joined)
              OutlinedButton.icon(
                icon: const Icon(Icons.logout),
                label: Text(strings.serverLeave),
                onPressed: () => _leave(server!),
              )
            else ...[
              FilledButton.icon(
                icon: const Icon(Icons.qr_code_scanner),
                label: Text(strings.serverScan),
                onPressed: _joining ? null : _scan,
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.content_paste),
                label: Text(strings.serverPaste),
                onPressed: _joining ? null : _paste,
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Asks for the text under the dashboard's QR code, closing with the code it
/// holds once that parses.
class _PasteDialog extends StatefulWidget {
  const _PasteDialog();

  @override
  State<_PasteDialog> createState() => _PasteDialogState();
}

class _PasteDialogState extends State<_PasteDialog> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    try {
      Navigator.pop(context, JoinCode.parse(_text.text, allowLocalServer: kDebugMode));
    } on FormatException {
      setState(() => _error = context.strings.serverBadCode);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return AlertDialog(
      title: Text(strings.serverPasteTitle),
      content: TextField(
        controller: _text,
        autofocus: true,
        maxLines: 4,
        minLines: 2,
        decoration: InputDecoration(hintText: strings.serverPasteHint, errorText: _error),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(strings.cancel)),
        FilledButton(onPressed: _submit, child: Text(strings.serverJoin)),
      ],
    );
  }
}
