import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:field_expense_manager/core/theme/app_theme.dart';

void main() {
  for (final entry in {'light': AppTheme.lightTheme, 'dark': AppTheme.darkTheme}.entries) {
    group('${entry.key} theme follows Material 3', () {
      final theme = entry.value;
      final scheme = theme.colorScheme;

      test('dialogs: 28 dp corners on surfaceContainerHigh', () {
        final shape = theme.dialogTheme.shape as RoundedRectangleBorder;
        expect((shape.borderRadius as BorderRadius).topLeft.x, 28);
        expect(theme.dialogTheme.backgroundColor, scheme.surfaceContainerHigh);
      });

      test('bottom sheets: 28 dp top corners with a drag handle', () {
        final shape = theme.bottomSheetTheme.shape as RoundedRectangleBorder;
        expect((shape.borderRadius as BorderRadius).topLeft.x, 28);
        expect(theme.bottomSheetTheme.showDragHandle, isTrue);
      });

      test('snackbars: floating, inverse surface, 4 dp corners', () {
        expect(theme.snackBarTheme.behavior, SnackBarBehavior.floating);
        expect(theme.snackBarTheme.backgroundColor, scheme.inverseSurface);
        expect(theme.snackBarTheme.actionTextColor, scheme.inversePrimary);
        final shape = theme.snackBarTheme.shape as RoundedRectangleBorder;
        expect((shape.borderRadius as BorderRadius).topLeft.x, 4);
      });

      test('container colour roles are defined (not left to defaults)', () {
        expect(scheme.secondaryContainer, isNot(scheme.secondary));
        expect(scheme.primaryContainer, isNot(scheme.primary));
        expect(scheme.inverseSurface, isNot(scheme.surface));
      });
    });
  }
}
