import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app_services.dart';
import '../data/backend_link.dart';
import '../domain/language_pack.dart';
import '../services/model_store.dart';
import 'add_language_screen.dart';
import 'common.dart';
import 'server_section.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final strings = context.strings;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.homeSettings)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(strings.languageHeading, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (services.packs.length > 1)
            _PackChooser(packs: services.packs, selected: services.pack.id)
          else
            Text(services.pack.name, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 8),
          // TODO(#78): offer to remove a language once the community decides what happens to its recordings and join.
          OutlinedButton.icon(
            icon: const Icon(Icons.add),
            label: Text(strings.addLanguageTitle),
            onPressed: () => _addLanguage(context),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(strings.updateOnMobileData),
            subtitle: Text(strings.updateOnMobileDataHint),
            value: services.updateOnMobileData,
            onChanged: (allowed) async {
              await services.chooseUpdateOnMobileData(allowed);
              if (!mounted) return;
              setState(() {});
            },
          ),
          const SizedBox(height: 24),
          Text(strings.scriptHeading, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: [
              for (final script in services.pack.scripts)
                ButtonSegment(
                  value: script.code,
                  label: Text(script.name, style: TextStyle(fontFamily: services.pack.fontFamily(script.code))),
                ),
            ],
            selected: {services.script.value},
            onSelectionChanged: (selection) async {
              await services.chooseScript(selection.single);
              if (!mounted) return;
              setState(() {});
            },
          ),
          const SizedBox(height: 24),
          if (services.pack.regions.isNotEmpty) ...[
            Text(strings.regionHeading, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            DropdownMenu<String>(
              initialSelection: services.region.value,
              dropdownMenuEntries: [
                for (final region in services.pack.regions) DropdownMenuEntry(value: region.code, label: region.name),
              ],
              onSelected: (code) async {
                if (code == null) return;
                await services.chooseRegion(code);
                if (!mounted) return;
                setState(() {});
              },
            ),
            const SizedBox(height: 24),
          ],
          const ServerSection(),
          const SizedBox(height: 24),
          Text(strings.speechModelHeading, style: theme.textTheme.titleMedium),
          if (services.pack.asrModels.isEmpty) Text(strings.noModels),
          for (final model in services.pack.asrModels) _ModelCard(model: model),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            icon: const Icon(Icons.gavel),
            label: Text(strings.licences),
            onPressed: () => showLicensePage(context: context, applicationName: strings.appTitle),
          ),
        ],
      ),
    );
  }
}

/// Opens Add a language, which switches to the pack added and returns to the home screen.
void _addLanguage(BuildContext context) {
  final services = context.services;
  final secrets = ServicesScope.secretsOf(context);
  final switchPack = ServicesScope.switchPackOf(context);
  final navigator = Navigator.of(context);
  navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => AddLanguageScreen(
        installer: services.installer,
        join: (packId, code) async {
          // The open pack's link is the one its screens watch, so it is joined in place and kept.
          if (packId == services.pack.id) return services.link.join(code);
          final link = await BackendLink.open(secrets, packId: packId);
          try {
            await link.join(code);
          } finally {
            link.dispose();
          }
        },
        open: (packId) async {
          await switchPack(packId);
          navigator.popUntil((route) => route.isFirst);
        },
        joinedServer: (packId) async {
          if (packId == services.pack.id) return _joinedServerOf(services.link);
          final link = await BackendLink.open(secrets, packId: packId);
          try {
            return _joinedServerOf(link);
          } finally {
            link.dispose();
          }
        },
      ),
    ),
  );
}

Uri? _joinedServerOf(BackendLink link) => link.status.value == LinkStatus.joined ? link.server : null;

class _PackChooser extends StatelessWidget {
  const _PackChooser({required this.packs, required this.selected});

  final List<LanguagePack> packs;
  final String selected;

  @override
  Widget build(BuildContext context) {
    return DropdownMenu<String>(
      initialSelection: selected,
      dropdownMenuEntries: [for (final pack in packs) DropdownMenuEntry(value: pack.id, label: pack.name)],
      onSelected: (id) {
        if (id == null || id == selected) return;
        _switchTo(context, id);
      },
    );
  }

  /// Opens pack [id], then returns to the home screen, or says why it could not.
  Future<void> _switchTo(BuildContext context, String id) async {
    final switchPack = ServicesScope.switchPackOf(context);
    final navigator = Navigator.of(context);
    final strings = context.strings;
    try {
      await switchPack(id);
    } on Object catch (error) {
      if (context.mounted) context.showMessage(strings.packSwitchFailed('$error'));
      return;
    }
    navigator.popUntil((route) => route.isFirst);
  }
}

/// Downloads, imports or removes one speech model.
class _ModelCard extends StatefulWidget {
  const _ModelCard({required this.model});

  final AsrModelInfo model;

  @override
  State<_ModelCard> createState() => _ModelCardState();
}

class _ModelCardState extends State<_ModelCard> {
  StreamSubscription<DownloadProgress>? _download;
  DownloadProgress? _progress;
  var _importing = false;

  @override
  void dispose() {
    // Leaves the partial file in place, so the next download resumes it.
    _download?.cancel();
    super.dispose();
  }

  void _startDownload() {
    final strings = context.strings;
    setState(() => _progress = const DownloadProgress(receivedBytes: 0, totalBytes: null));
    _download = context.services.models
        .download(widget.model)
        .listen(
          (progress) => setState(() => _progress = progress),
          onError: (Object error) {
            if (!mounted) return;
            setState(() => _clearDownload());
            context.showMessage(strings.modelFailed('$error'));
          },
          onDone: () {
            if (mounted) setState(_clearDownload);
          },
        );
  }

  void _cancelDownload() {
    _download?.cancel();
    setState(_clearDownload);
  }

  void _clearDownload() {
    _download = null;
    _progress = null;
  }

  Future<void> _import() async {
    final models = context.services.models;
    final strings = context.strings;
    final picked = await FilePicker.pickFiles(dialogTitle: strings.modelImport);
    if (picked.isEmpty) return;
    setState(() => _importing = true);
    try {
      final files = [
        for (final file in picked)
          if (file.path != null) File(file.path!),
      ];
      await models.importFiles(widget.model, files);
    } on Object catch (error) {
      if (mounted) context.showMessage(strings.modelFailed('$error'));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _remove() async {
    await context.services.models.remove(widget.model);
    if (!mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final strings = context.strings;
    final model = widget.model;
    final installed = services.models.isInstalled(model);
    final partial = !installed && services.models.hasPartialFiles(model);
    final languages = model.languages.map(services.pack.languageName).join(', ');
    final progress = _progress;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Row(
              children: [
                Icon(installed ? Icons.check_circle : Icons.cloud_download, size: 32),
                const SizedBox(width: 8),
                Expanded(child: Text(model.id, style: Theme.of(context).textTheme.titleMedium)),
              ],
            ),
            Text(strings.modelTrainedOn(languages), style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(strings.modelDetails(model.licence, model.sizeMegabytes)),
            if (progress != null) LinearProgressIndicator(value: progress.fraction),
            if (_importing) const LinearProgressIndicator(),
            if (installed)
              OutlinedButton.icon(icon: const Icon(Icons.delete), label: Text(strings.modelRemove), onPressed: _remove)
            else if (progress != null)
              OutlinedButton.icon(
                icon: const Icon(Icons.pause),
                label: Text(strings.cancel),
                onPressed: _cancelDownload,
              )
            else ...[
              FilledButton.icon(
                icon: const Icon(Icons.download),
                label: Text(strings.modelDownload),
                onPressed: _importing ? null : _startDownload,
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.file_open),
                label: Text(strings.modelImport),
                onPressed: _importing ? null : _import,
              ),
              Text(
                strings.modelImportHint(model.files.map((file) => file.name).join(', ')),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (partial)
                OutlinedButton.icon(
                  icon: const Icon(Icons.delete),
                  label: Text(strings.modelRemovePartial),
                  onPressed: _importing ? null : _remove,
                ),
            ],
          ],
        ),
      ),
    );
  }
}
