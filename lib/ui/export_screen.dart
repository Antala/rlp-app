import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../data/export.dart';
import '../domain/calendar_date.dart';
import 'common.dart';

/// Builds the export zip and hands it to the system share sheet, from which
/// it can be saved to files or passed to the data keeper.
// TODO: sync to community-controlled storage once custody is agreed (rlp-software roadmap phase 1)
class ExportScreen extends StatefulWidget {
  const ExportScreen({super.key});

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  var _exporting = false;

  Future<void> _export() async {
    final services = context.services;
    final strings = context.strings;
    final box = context.findRenderObject() as RenderBox?;
    setState(() => _exporting = true);
    try {
      await _deleteEarlierExports(services.scratch);
      final today = CalendarDate.today();
      final zip = File('${services.scratch.path}/${services.pack.id}-$today.zip');
      await writeExport(services.store, zip, on: today);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(zip.path, mimeType: 'application/zip')],
          sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } on Exception catch (error) {
      if (mounted) context.showMessage(strings.exportFailed('$error'));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final store = context.services.store;
    final plan = ExportPlan.from(
      speakers: store.speakers,
      recordings: store.recordings,
      validations: store.validations,
    );
    final withdrawn = plan.speakers.where((speaker) => speaker.withdrawn).length;
    return Scaffold(
      appBar: AppBar(title: Text(strings.homeExport)),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.folder_zip, size: 96),
            const SizedBox(height: 16),
            Text(
              strings.exportSummary(plan.recordings.length, plan.speakers.length - withdrawn, withdrawn),
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(Icons.shield, size: 32),
                const SizedBox(width: 8),
                Expanded(child: Text(strings.exportNote)),
              ],
            ),
            const SizedBox(height: 24),
            if (_exporting) const LinearProgressIndicator(),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.ios_share),
              label: Text(strings.exportButton),
              onPressed: _exporting ? null : _export,
            ),
          ],
        ),
      ),
    );
  }
}

/// Removes zips left from earlier exports; each holds a copy of every recording.
Future<void> _deleteEarlierExports(Directory scratch) async {
  await for (final entry in scratch.list()) {
    if (entry is File && entry.path.endsWith('.zip')) {
      await entry.delete();
    }
  }
}
