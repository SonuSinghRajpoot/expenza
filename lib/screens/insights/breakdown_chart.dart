import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:gap/gap.dart';

import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../dashboard/trip_card.dart' show formatInr;
import '../../widgets/expense_icon.dart';

/// One slice of a breakdown: a category or sub-category.
class BreakdownItem {
  final String label;
  final double amount;
  final int count;
  final Color color;

  /// Category whose icon (custom or built-in) the legend shows.
  final String iconHead;
  final String? iconSubHead;

  const BreakdownItem({
    required this.label,
    required this.amount,
    required this.count,
    required this.color,
    required this.iconHead,
    this.iconSubHead,
  });
}

/// "56%", or "<1%" for tiny shares.
String formatShare(double share) {
  final p = share * 100;
  if (p > 0 && p < 1) return '<1%';
  return '${p.round()}%';
}

/// Distinct colours for sub-categories: the category's own colour first,
/// then other hues; "Other"/"Others" is always grey.
List<Color> subCategoryColors(Color headColor, List<String> names) {
  const grey = Color(0xFF94A3B8);
  const palette = [
    Color(0xFF2563EB),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFF8B5CF6),
    Color(0xFFEC4899),
    Color(0xFF06B6D4),
    Color(0xFFF97316),
    Color(0xFF84CC16),
    Color(0xFFEF4444),
    Color(0xFF0D9488),
  ];
  final colors = [headColor, ...palette.where((c) => c.toARGB32() != headColor.toARGB32())];
  var next = 0;
  return [for (final n in names) (n == 'Other' || n == 'Others') ? grey : colors[(next++) % colors.length]];
}

/// A donut chart with a legend. Tapping a slice (or its legend dot area)
/// highlights it and shows its amount in the centre; tapping a legend row
/// opens it via [onOpen].
class BreakdownCard extends StatefulWidget {
  final List<BreakdownItem> items;
  final double total;
  final void Function(int index)? onOpen;

  /// Label for the centre when nothing is selected.
  final String centerLabel;

  const BreakdownCard({super.key, required this.items, required this.total, this.onOpen, this.centerLabel = 'Total'});

  @override
  State<BreakdownCard> createState() => _BreakdownCardState();
}

class _BreakdownCardState extends State<BreakdownCard> with SingleTickerProviderStateMixin {
  int? _selected;
  late final AnimationController _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void initState() {
    super.initState();
    _intro.forward();
  }

  @override
  void didUpdateWidget(covariant BreakdownCard old) {
    super.didUpdateWidget(old);
    if (_selected != null && _selected! >= widget.items.length) _selected = null;
    // New data (another scope): sweep in again.
    if (old.total != widget.total || old.items.length != widget.items.length) {
      _intro.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  void _toggle(int? i) => setState(() => _selected = (i == _selected) ? null : i);

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final border = AppDesign.borderOf(context);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion) _intro.value = 1;

    return Material(
      color: AppDesign.surfaceElevatedOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
            child: Center(
              child: Semantics(
                label: [
                  for (var i = 0; i < items.length; i++)
                    '${items[i].label} ${formatShare(widget.total == 0 ? 0 : items[i].amount / widget.total)}',
                ].join(', '),
                excludeSemantics: true,
                child: _Donut(
                  items: items,
                  total: widget.total,
                  selected: _selected,
                  progress: _intro,
                  onSlice: _toggle,
                  center: _center(context),
                ),
              ),
            ),
          ),
          for (var i = 0; i < items.length; i++) ...[
            Divider(height: 1, thickness: 1, indent: i == 0 ? 0 : 64, color: border),
            _LegendRow(
              item: items[i],
              share: widget.total == 0 ? 0 : items[i].amount / widget.total,
              selected: _selected == i,
              onTap: widget.onOpen == null ? () => _toggle(i) : () => widget.onOpen!(i),
              showChevron: widget.onOpen != null,
            ),
          ],
        ],
      ),
    );
  }

  Widget _center(BuildContext context) {
    final sel = _selected == null ? null : widget.items[_selected!];
    final secondary = AppDesign.textSecondaryOf(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: Column(
        key: ValueKey(_selected),
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            sel?.label ?? widget.centerLabel,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodyMediumOf(context).copyWith(
              fontSize: 13,
              color: sel == null ? secondary : sel.color,
              fontWeight: sel == null ? FontWeight.w500 : FontWeight.w600,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatInr(sel?.amount ?? widget.total),
              style: AppTextStyles.bodyLargeOf(context).copyWith(fontSize: 20, fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            sel == null
                ? '${widget.items.length} ${widget.items.length == 1 ? 'part' : 'parts'}'
                : formatShare(widget.total == 0 ? 0 : sel.amount / widget.total),
            style: AppTextStyles.captionOf(context),
          ),
        ],
      ),
    );
  }
}

class _Donut extends StatelessWidget {
  final List<BreakdownItem> items;
  final double total;
  final int? selected;
  final Animation<double> progress;
  final ValueChanged<int?> onSlice;
  final Widget center;

  const _Donut({
    required this.items,
    required this.total,
    required this.selected,
    required this.progress,
    required this.onSlice,
    required this.center,
  });

  static const double size = 208;
  static const double stroke = 30;

  int? _hit(Offset p) {
    final c = const Offset(size / 2, size / 2);
    final d = p - c;
    final r = d.distance;
    const outer = size / 2;
    const inner = outer - stroke - 6;
    if (r < inner - 6) return -1; // centre: clear selection
    if (r > outer + 4) return null;
    var a = math.atan2(d.dy, d.dx) + math.pi / 2; // 0 at the top, clockwise
    if (a < 0) a += 2 * math.pi;
    var start = 0.0;
    for (var i = 0; i < items.length; i++) {
      final sweep = total == 0 ? 0 : items[i].amount / total * 2 * math.pi;
      if (a >= start && a < start + sweep) return i;
      start += sweep;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (details) {
        final i = _hit(details.localPosition);
        if (i == null) return;
        onSlice(i < 0 ? selected : i); // tapping the centre toggles off
      },
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedBuilder(
              animation: progress,
              builder: (context, _) => CustomPaint(
                size: const Size.square(size),
                painter: _DonutPainter(
                  values: [for (final i in items) i.amount],
                  colors: [for (final i in items) i.color],
                  total: total,
                  selected: selected,
                  progress: Curves.easeOutCubic.transform(progress.value),
                  track: AppDesign.borderOf(context),
                ),
              ),
            ),
            SizedBox(width: size - 2 * stroke - 28, child: center),
          ],
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<double> values;
  final List<Color> colors;
  final double total;
  final int? selected;
  final double progress;
  final Color track;

  _DonutPainter({
    required this.values,
    required this.colors,
    required this.total,
    required this.selected,
    required this.progress,
    required this.track,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = _Donut.stroke;
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - stroke / 2 - 4;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track.withValues(alpha: 0.5),
    );
    if (total <= 0) return;

    final gap = values.where((v) => v > 0).length > 1 ? 0.035 : 0.0; // ~2°
    var start = -math.pi / 2;
    final available = 2 * math.pi * progress;
    var drawn = 0.0;
    for (var i = 0; i < values.length; i++) {
      final full = values[i] / total * 2 * math.pi;
      if (full <= 0) continue;
      final sweep = math.min(full, available - drawn);
      if (sweep <= 0) break;
      final isSel = selected == i;
      final dim = selected != null && !isSel;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSel ? stroke + 8 : stroke
        ..color = dim ? colors[i].withValues(alpha: 0.35) : colors[i];
      final g = math.min(gap, sweep * 0.4);
      canvas.drawArc(rect, start + g / 2, sweep - g, false, paint);
      start += full;
      drawn += full;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.progress != progress ||
      old.selected != selected ||
      old.total != total ||
      old.track != track ||
      !_listEquals(old.values, values) ||
      !_listEquals(old.colors, colors);

  static bool _listEquals<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

class _LegendRow extends StatelessWidget {
  final BreakdownItem item;
  final double share;
  final bool selected;
  final bool showChevron;
  final VoidCallback onTap;

  const _LegendRow({
    required this.item,
    required this.share,
    required this.selected,
    required this.showChevron,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label:
          '${item.label}, ${formatInr(item.amount)}, ${formatShare(share)}, '
          '${item.count} ${item.count == 1 ? 'expense' : 'expenses'}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          color: selected ? item.color.withValues(alpha: 0.08) : Colors.transparent,
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: item.color.withValues(alpha: 0.14), shape: BoxShape.circle),
                child: Center(child: ExpenseIcon(head: item.iconHead, subHead: item.iconSubHead, color: item.color, size: 18)),
              ),
              const Gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyLargeOf(context).copyWith(fontSize: 16, fontWeight: FontWeight.w500),
                    ),
                    Text(
                      '${item.count} ${item.count == 1 ? 'expense' : 'expenses'}',
                      style: AppTextStyles.captionOf(context),
                    ),
                  ],
                ),
              ),
              const Gap(8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatInr(item.amount),
                    style: AppTextStyles.bodyLargeOf(context).copyWith(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    formatShare(share),
                    style: AppTextStyles.captionOf(context).copyWith(color: item.color, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              if (showChevron) ...[const Gap(4), Icon(Icons.chevron_right, color: AppDesign.textTertiaryOf(context))],
            ],
          ),
        ),
      ),
    );
  }
}
