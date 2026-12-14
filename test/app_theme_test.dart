import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/app.dart';

void main() {
  for (final brightness in Brightness.values) {
    test('the floating button and selected chips are soft surfaces in $brightness', () {
      final theme = appTheme(brightness);
      final colours = theme.colorScheme;
      expect(theme.floatingActionButtonTheme.backgroundColor, colours.surfaceContainerHigh);
      expect(theme.floatingActionButtonTheme.foregroundColor, colours.primary);
      expect(theme.chipTheme.selectedColor, colours.surfaceContainerHighest);
    });
  }
}
