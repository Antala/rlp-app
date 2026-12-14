import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/app_version.dart';

void main() {
  test('matches the version in pubspec.yaml', () {
    final line = File('pubspec.yaml').readAsLinesSync().firstWhere((line) => line.startsWith('version:'));
    final version = line.split(':').last.trim().split('+').first;
    expect(appVersion, version);
  });
}
