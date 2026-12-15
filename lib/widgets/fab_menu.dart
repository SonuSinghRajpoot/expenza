import 'package:flutter/material.dart';

import '../core/utils/ui_feedback.dart';

/// One choice in a [FabMenu].
class FabMenuItem<T> {
  final IconData icon;
  final String label;
  final T value;

  /// When set, the item is greyed out and this says why.
  final String? disabledReason;

  const FabMenuItem({
    required this.icon,
    required this.label,
    required this.value,
    this.disabledReason,
  });
}

/// Material 3 Expressive FAB menu: the floating button opens a short list of
/// actions stacked above it, over a scrim, and turns into a close button.
/// Returns the chosen item's value, or null if dismissed.
Future<T?> showFabMenu<T>(
  BuildContext context, {
  required List<FabMenuItem<T>> items,
  String closeTooltip = 'Close',
}) {
  UiFeedback.tap();
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: closeTooltip,
    barrierColor: Colors.black.withValues(alpha: 0.32),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, _) => _FabMenuPage<T>(items: items, closeTooltip: closeTooltip),
    transitionBuilder: (ctx, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    ),
  );
}

class _FabMenuPage<T> extends StatelessWidget {
  final List<FabMenuItem<T>> items;
  final String closeTooltip;

  const _FabMenuPage({required this.items, required this.closeTooltip});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final animation = ModalRoute.of(context)?.animation ?? kAlwaysCompleteAnimation;
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomRight,
        child: Padding(
          // Same spot as Scaffold's end-float FAB.
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                _AnimatedItem(
                  animation: animation,
                  // Items nearest the button appear first.
                  delay: (items.length - 1 - i) / (items.length + 1),
                  child: _ItemButton<T>(item: items[i]),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 4),
              FloatingActionButton(
                heroTag: null,
                tooltip: closeTooltip,
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                shape: const CircleBorder(),
                onPressed: () => Navigator.pop(context),
                child: RotationTransition(
                  turns: Tween(begin: -0.125, end: 0.0).animate(animation),
                  child: const Icon(Icons.close),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnimatedItem extends StatelessWidget {
  final Animation<double> animation;
  final double delay;
  final Widget child;

  const _AnimatedItem({required this.animation, required this.delay, required this.child});

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Interval(delay.clamp(0.0, 0.6), 1.0, curve: Curves.easeOutBack),
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(curved),
        child: child,
      ),
    );
  }
}

class _ItemButton<T> extends StatelessWidget {
  final FabMenuItem<T> item;

  const _ItemButton({required this.item});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = item.disabledReason == null;
    final fg = enabled ? scheme.onPrimaryContainer : scheme.onSurface.withValues(alpha: 0.5);
    return Material(
      color: enabled ? scheme.primaryContainer : scheme.surfaceContainerHighest,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? () => Navigator.pop(context, item.value) : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56, maxWidth: 300),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 24, 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(item.icon, color: fg),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.label,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(color: fg, fontWeight: FontWeight.w600),
                      ),
                      if (!enabled)
                        Text(
                          item.disabledReason!,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: fg),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
