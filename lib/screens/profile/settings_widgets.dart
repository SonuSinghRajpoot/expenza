import 'package:flutter/material.dart';
import 'package:gap/gap.dart';

import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';

/// Amber used for "needs attention" text on settings screens (same as the
/// home screen's "without bill" and Submitted colour).
Color settingsWarningColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? AppDesign.warningDark
        : const Color(0xFFB45309);

/// The outlined card used across the home and settings screens.
class OutlinedCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;

  const OutlinedCard({super.key, required this.child, this.onTap, this.padding});

  @override
  Widget build(BuildContext context) {
    final content = padding == null ? child : Padding(padding: padding!, child: child);
    return Material(
      color: AppDesign.surfaceElevatedOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppDesign.borderOf(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}

/// A titled group of [SettingsTile]s in one outlined card, separated by
/// inset dividers (Material 3 list pattern).
class SettingsSection extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const SettingsSection({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 16, bottom: 8),
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: AppTextStyles.bodyMediumOf(context).copyWith(
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ),
          OutlinedCard(
            child: Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 56,
                      color: AppDesign.borderOf(context),
                    ),
                  children[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One settings row: icon, title, current value, and a full-width tap
/// target (at least 56 dp tall). Shows a chevron when it opens something.
class SettingsTile extends StatelessWidget {
  final IconData? icon;

  /// Replaces [icon] when the row needs its own leading widget.
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Color? subtitleColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showChevron;

  const SettingsTile({
    super.key,
    this.icon,
    this.leading,
    required this.title,
    this.subtitle,
    this.subtitleColor,
    this.trailing,
    this.onTap,
    this.showChevron = true,
  });

  @override
  Widget build(BuildContext context) {
    final secondary = AppDesign.textSecondaryOf(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          child: Row(
            children: [
              leading ?? Icon(icon, size: 24, color: secondary),
              const Gap(16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: AppTextStyles.bodyLargeOf(context).copyWith(
                        fontWeight: FontWeight.w500,
                        fontSize: 16,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const Gap(2),
                      Text(
                        subtitle!,
                        style: AppTextStyles.bodyMediumOf(context).copyWith(
                          fontSize: 14,
                          color: subtitleColor ?? secondary,
                          fontWeight: subtitleColor != null ? FontWeight.w500 : null,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const Gap(8), trailing!],
              if (trailing == null && onTap != null && showChevron)
                Icon(Icons.chevron_right_rounded, color: AppDesign.textTertiaryOf(context)),
            ],
          ),
        ),
      ),
    );
  }
}
