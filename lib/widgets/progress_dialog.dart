import 'package:flutter/material.dart';
import 'package:gap/gap.dart';

/// Material 3 progress dialog: spinner and a short message, not dismissible
/// by tapping outside or Back. Close it with Navigator.pop(context).
Future<void> showProgressDialog(BuildContext context, String message) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox.square(
              dimension: 28,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            const Gap(20),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    ),
  );
}
