import 'package:flutter/material.dart';

import 'common.dart';
import 'export_screen.dart';
import 'settings_screen.dart';
import 'speakers_screen.dart';
import 'uploads_screen.dart';

/// Lists the volunteers' tools, kept off home so that it stays simple; nothing here is locked.
class VolunteerScreen extends StatelessWidget {
  const VolunteerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final tools = [
      (Icons.badge, strings.homeSpeakers, const SpeakersScreen()),
      (Icons.ios_share, strings.homeExport, const ExportScreen()),
      (Icons.cloud_upload, strings.homeUploads, const UploadsScreen()),
      (Icons.settings, strings.homeSettings, const SettingsScreen()),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(strings.homeVolunteers)),
      body: ListView(
        children: [
          for (final (icon, label, screen) in tools)
            ListTile(
              leading: Icon(icon),
              title: Text(label),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen)),
            ),
        ],
      ),
    );
  }
}
