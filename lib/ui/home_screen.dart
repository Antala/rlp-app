import 'package:flutter/material.dart';

import 'common.dart';
import 'export_screen.dart';
import 'phrasebook_screen.dart';
import 'point_screen.dart';
import 'record_screens.dart';
import 'settings_screen.dart';
import 'speakers_screen.dart';
import 'uploads_screen.dart';
import 'validate_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _open(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final tiles = [
      (Icons.menu_book, strings.homePhrasebook, const PhrasebookScreen()),
      if (context.services.pack.prompts.any((prompt) => prompt.picture != null))
        (Icons.touch_app, strings.homePoint, const PointScreen()),
      (Icons.mic, strings.homeRecord, const RecordStartScreen()),
      (Icons.fact_check, strings.homeValidate, const ValidateStartScreen()),
      (Icons.badge, strings.homeSpeakers, const SpeakersScreen()),
      (Icons.ios_share, strings.homeExport, const ExportScreen()),
      (Icons.cloud_upload, strings.homeUploads, const UploadsScreen()),
      (Icons.settings, strings.homeSettings, const SettingsScreen()),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(context.services.pack.name)),
      body: GridView.count(
        crossAxisCount: MediaQuery.sizeOf(context).width > 600 ? 3 : 2,
        padding: const EdgeInsets.all(12),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        children: [
          for (final (icon, label, screen) in tiles)
            BigTile(icon: icon, label: label, onTap: () => _open(context, screen)),
        ],
      ),
    );
  }
}
