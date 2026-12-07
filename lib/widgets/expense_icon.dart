import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/constants/category_settings.dart';
import '../core/constants/expense_icons.dart';

/// The icon for a head / sub-head: the user's own SVG if they added one in
/// Settings › Categories, otherwise the built-in icon.
///
/// Custom SVGs are drawn in [color] (or the surrounding icon colour), like
/// the built-in icons, so they suit both themes and the selected state.
class ExpenseIcon extends StatelessWidget {
  final String head;
  final String? subHead;
  final double size;
  final Color? color;

  const ExpenseIcon({super.key, required this.head, this.subHead, this.size = 24, this.color});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<CategorySettings>(
      valueListenable: categorySettingsListenable,
      builder: (context, settings, _) {
        // A sub-head without its own icon shows its head's, as built-in
        // icons do.
        final sub = subHead;
        final svg =
            settings.svgFor(head, sub) ??
            (sub == null || hasBuiltInSubHeadIcon(head, sub) ? null : settings.svgFor(head, null));
        final fallback = Icon(getExpenseIcon(head, subHead), size: size, color: color);
        if (svg == null) return fallback;
        final tint = color ?? IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface;
        return SvgIconView(svg: svg, size: size, color: tint, fallback: fallback);
      },
    );
  }
}

/// Draws SVG code at [size] in [color]; shows [fallback] if it can't.
class SvgIconView extends StatelessWidget {
  final String svg;
  final double size;
  final Color color;
  final Widget? fallback;

  const SvgIconView({super.key, required this.svg, required this.size, required this.color, this.fallback});

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: SvgPicture.string(
        svg,
        width: size,
        height: size,
        fit: BoxFit.contain,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        errorBuilder: (context, _, _) => fallback ?? Icon(Icons.broken_image_outlined, size: size, color: color),
      ),
    );
  }
}

/// Checks pasted SVG code. Returns null if it can be drawn, otherwise a
/// message for the user.
Future<String?> validateSvgIcon(String code) async {
  final text = code.trim();
  if (text.isEmpty) return 'Paste the SVG code first.';
  if (text.length > CategorySettingsNotifier.maxSvgLength) {
    return 'This SVG is too large (over ${CategorySettingsNotifier.maxSvgLength ~/ 1000} KB). Use a simple icon.';
  }
  if (!text.contains('<svg')) return "This doesn't look like SVG code. It should start with <svg.";
  try {
    final info = await vg.loadPicture(SvgStringLoader(text), null);
    final ok = info.size.width > 0 && info.size.height > 0;
    info.picture.dispose();
    return ok ? null : 'The SVG has no size. Add a viewBox, for example viewBox="0 0 24 24".';
  } catch (_) {
    return "This SVG couldn't be read. Check that the code is complete.";
  }
}
