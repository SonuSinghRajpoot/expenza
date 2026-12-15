import 'package:flutter/material.dart';

import '../core/utils/ui_feedback.dart';

/// The app's switch: Material 3's switch one size smaller (80 %, about
/// 42 × 26 dp instead of 52 × 32), which sits better beside 14–16 sp text.
/// The touch area stays the full 48 dp.
class CompactSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;

  const CompactSwitch({super.key, required this.value, required this.onChanged});

  static const double scale = 0.8;

  @override
  Widget build(BuildContext context) {
    // Shrinks towards the right edge so it lines up with row text margins.
    return Transform.scale(
      scale: scale,
      alignment: Alignment.centerRight,
      child: Switch(
        value: value,
        onChanged: onChanged == null
            ? null
            : (v) {
                UiFeedback.tap();
                onChanged!(v);
              },
      ),
    );
  }
}

/// A list row with a title and a [CompactSwitch]; tapping anywhere on the
/// row toggles it, and screen readers announce the row as one switch.
class CompactSwitchListTile extends StatelessWidget {
  final Widget title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final EdgeInsetsGeometry? contentPadding;
  final bool dense;

  const CompactSwitchListTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.contentPadding,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: ListTile(
        contentPadding: contentPadding,
        dense: dense,
        title: title,
        subtitle: subtitle,
        trailing: CompactSwitch(value: value, onChanged: onChanged),
        onTap: onChanged == null
            ? null
            : () {
                UiFeedback.tap();
                onChanged!(!value);
              },
      ),
    );
  }
}
