import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Small, consistent feedback: Undo snackbars and haptics.
class UiFeedback {
  UiFeedback._();

  /// Shows [message] with an Undo action for a few seconds. [onUndo] runs if
  /// the user taps Undo; its errors are shown in a snackbar.
  static void undo(
    ScaffoldMessengerState messenger,
    String message,
    Future<void> Function() onUndo,
  ) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 5),
          persist: false,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              try {
                await onUndo();
              } catch (_) {
                messenger.showSnackBar(const SnackBar(content: Text("Couldn't undo. Try again.")));
              }
            },
          ),
        ),
      );
  }

  /// A light tap: toggles, selecting a row.
  static void tap() => HapticFeedback.selectionClick();

  /// Long-press, picking up a row to move it.
  static void longPress() => HapticFeedback.mediumImpact();

  /// Something finished well, e.g. AI-Scan filled the form.
  static void success() => HapticFeedback.lightImpact();
}
