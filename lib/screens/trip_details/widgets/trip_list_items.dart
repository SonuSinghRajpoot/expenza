import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/expense_icons.dart';
import '../../../core/theme/app_design.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../models/advance.dart';
import '../../../models/expense.dart';
import '../../dashboard/trip_card.dart' show formatInr, tripStatusColor;
import '../../../widgets/expense_icon.dart';

/// "Tue, 3 Dec" for list group headers.
String formatDayHeader(DateTime d) => DateFormat('EEE, d MMM').format(d);

/// One row of an outlined list card. Consecutive rows with [isFirst] /
/// [isLast] set form a single card with rounded ends and inset dividers,
/// while each row stays its own widget (so it can still be dragged).
class ListCardSegment extends StatelessWidget {
  final bool isFirst;
  final bool isLast;
  final VoidCallback? onTap;
  final Widget child;

  const ListCardSegment({
    super.key,
    required this.isFirst,
    required this.isLast,
    required this.child,
    this.onTap,
  });

  static const double _radius = 16;

  @override
  Widget build(BuildContext context) {
    final border = AppDesign.borderOf(context);
    final radius = BorderRadius.vertical(
      top: Radius.circular(isFirst ? _radius : 0),
      bottom: Radius.circular(isLast ? _radius : 0),
    );
    return ClipRRect(
      borderRadius: radius,
      child: Stack(
        children: [
          // A fully rounded outlined box that extends past this row where
          // the card continues; clipping leaves just this row's part.
          Positioned(
            left: 0,
            right: 0,
            top: isFirst ? 0 : -_radius * 2,
            bottom: isLast ? 0 : -_radius * 2,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppDesign.surfaceElevatedOf(context),
                borderRadius: BorderRadius.circular(_radius),
                border: Border.all(color: border),
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  child,
                  if (!isLast)
                    Divider(height: 1, thickness: 1, indent: 68, color: border),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Day header above a group of expenses: "Tue, 3 Dec".
class DayHeader extends StatelessWidget {
  final DateTime date;

  const DayHeader({super.key, required this.date});

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.bodyMediumOf(context).copyWith(
      fontWeight: FontWeight.w600,
      color: AppDesign.textSecondaryOf(context),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(formatDayHeader(date), style: style),
    );
  }
}

/// Category icon in a tonal circle.
class _LeadingIcon extends StatelessWidget {
  final IconData? icon;

  /// An expense's category icon (custom SVG or built-in), instead of [icon].
  final ({String head, String? subHead})? category;
  final Color color;

  const _LeadingIcon({this.icon, this.category, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: category != null
          ? ExpenseIcon(head: category!.head, subHead: category!.subHead, color: color, size: 20)
          : Icon(icon, color: color, size: 20),
    );
  }
}

/// Amber "No bill" chip: the bill is what reimbursement depends on.
class NoBillChip extends StatelessWidget {
  const NoBillChip({super.key});

  @override
  Widget build(BuildContext context) {
    final warn = tripStatusColor(context, 'In-process');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: warn.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'No bill',
        style: AppTextStyles.captionOf(context).copyWith(
          color: warn,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Muted "bill attached" mark: one photo tile, or for several bills a small
/// stack of tiles fanned out around the stack's bottom-middle point.
class BillAttachedIcon extends StatelessWidget {
  final int count;
  const BillAttachedIcon({super.key, required this.count});

  static const double _w = 9;
  static const double _h = 10.8;

  @override
  Widget build(BuildContext context) {
    final muted = AppDesign.textTertiaryOf(context);
    final fill = AppDesign.surfaceElevatedOf(context);

    Widget tile() => Container(
          width: _w,
          height: _h,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(1.8),
            border: Border.all(color: muted, width: 1),
          ),
          alignment: Alignment.bottomCenter,
          child: Icon(Icons.landscape_rounded, size: 6.6, color: muted),
        );

    // Back tiles first, front (upright) tile last.
    final angles = count <= 1
        ? const [0.0]
        : count == 2
            ? const [-0.30, 0.0]
            : const [-0.36, 0.36, 0.0];

    return Semantics(
      label: count == 1 ? 'Bill attached' : '$count bills attached',
      excludeSemantics: true,
      child: SizedBox(
        width: 16,
        height: _h + 1.2,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            for (final a in angles)
              Transform.rotate(
                angle: a,
                alignment: Alignment.bottomCenter,
                child: tile(),
              ),
          ],
        ),
      ),
    );
  }
}

/// Expense row: icon, sub-head, route/city on one line and the remark on
/// the next, amount, and whether a bill is attached.
class ExpenseListItemWidget extends StatelessWidget {
  final Expense expense;
  final VoidCallback? onTap;
  final bool isFirst;
  final bool isLast;

  /// Shown above the row when it starts a new day.
  final Widget? header;

  /// Puts the date in front of the location, for lists not grouped by day.
  final bool showDate;

  const ExpenseListItemWidget({
    super.key,
    required this.expense,
    this.onTap,
    this.isFirst = true,
    this.isLast = true,
    this.header,
    this.showDate = false,
  });

  @override
  Widget build(BuildContext context) {
    final secondary = AppDesign.textSecondaryOf(context);
    final to = expense.toCity?.trim() ?? '';
    final place = expense.city.isEmpty
        ? ''
        : (to.isNotEmpty && to != expense.city ? '${expense.city} → $to' : expense.city);
    final notes = expense.notes?.trim() ?? '';
    final hasBill = expense.billPaths.isNotEmpty;
    final multiDay = !DateUtils.isSameDay(expense.startDate, expense.endDate);
    final title = expense.subHead?.isNotEmpty == true ? expense.subHead! : expense.head;
    final secondaryStyle = AppTextStyles.bodyMediumOf(context).copyWith(
      fontSize: 13,
      color: secondary,
    );

    final row = ListCardSegment(
      isFirst: isFirst,
      isLast: isLast,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            _LeadingIcon(
              category: (head: expense.head, subHead: expense.subHead),
              color: getExpenseHeadColor(expense.head),
            ),
            const Gap(12),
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
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (place.isNotEmpty || multiDay || showDate)
                    Text(
                      [
                        if (showDate) formatDayHeader(expense.startDate),
                        if (place.isNotEmpty) place,
                        if (multiDay)
                          'until ${DateFormat('d MMM').format(expense.endDate)}',
                      ].join(' · '),
                      style: secondaryStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (notes.isNotEmpty)
                    Text(
                      notes,
                      style: secondaryStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            const Gap(12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatInr(expense.amount),
                  style: AppTextStyles.bodyLargeOf(context).copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
                const Gap(4),
                hasBill
                    ? BillAttachedIcon(count: expense.billPaths.length)
                    : const NoBillChip(),
              ],
            ),
          ],
        ),
      ),
    );

    if (header == null) return row;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [header!, row],
    );
  }
}

/// Advance row: date, note, and the amount received (+₹).
class AdvanceListItemWidget extends StatelessWidget {
  final Advance advance;
  final VoidCallback? onTap;
  final bool isFirst;
  final bool isLast;

  const AdvanceListItemWidget({
    super.key,
    required this.advance,
    this.onTap,
    this.isFirst = true,
    this.isLast = true,
  });

  @override
  Widget build(BuildContext context) {
    final notes = advance.notes?.trim() ?? '';
    final green = tripStatusColor(context, 'Settled');
    return ListCardSegment(
      isFirst: isFirst,
      isLast: isLast,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            _LeadingIcon(icon: Icons.payments_outlined, color: green),
            const Gap(12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Advance received',
                    style: AppTextStyles.bodyLargeOf(context).copyWith(
                      fontWeight: FontWeight.w500,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    [formatDayHeader(advance.date), if (notes.isNotEmpty) notes].join(' · '),
                    style: AppTextStyles.bodyMediumOf(context).copyWith(
                      fontSize: 13,
                      color: AppDesign.textSecondaryOf(context),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const Gap(12),
            Text(
              '+${formatInr(advance.amount)}',
              style: AppTextStyles.bodyLargeOf(context).copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 16,
                color: green,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
