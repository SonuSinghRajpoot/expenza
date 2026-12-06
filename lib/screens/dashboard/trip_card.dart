import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../../models/trip.dart';
import '../../providers/trip_provider.dart';
import '../trip_details/trip_details_screen.dart';

/// One colour per trip status, used everywhere on the home screen:
/// Active = primary blue, Submitted = amber (awaiting payment),
/// Settled = green.
Color tripStatusColor(BuildContext context, String status) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  switch (status) {
    case 'In-process':
      return dark ? AppDesign.warningDark : const Color(0xFFB45309);
    case 'Settled':
      return dark ? AppDesign.successDark : const Color(0xFF047857);
    default:
      return Theme.of(context).colorScheme.primary;
  }
}

String tripStatusLabel(String status) {
  switch (status) {
    case 'In-process':
      return 'Submitted';
    case 'Settled':
      return 'Settled';
    default:
      return 'Active';
  }
}

final NumberFormat _inr = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);

String formatInr(double amount) => _inr.format(amount);

/// "1–6 Dec 2026 · 6 days", "28 Nov – 3 Dec 2026 · 6 days",
/// "From 1 Dec 2026 · ongoing".
String formatTripDates(DateTime start, DateTime? end) {
  if (end == null) return 'From ${DateFormat('d MMM yyyy').format(start)} · ongoing';
  final days = DateTime(end.year, end.month, end.day)
          .difference(DateTime(start.year, start.month, start.day))
          .inDays +
      1;
  final String range;
  if (start.year == end.year && start.month == end.month) {
    range = start.day == end.day
        ? DateFormat('d MMM yyyy').format(start)
        : '${start.day}–${DateFormat('d MMM yyyy').format(end)}';
  } else if (start.year == end.year) {
    range = '${DateFormat('d MMM').format(start)} – ${DateFormat('d MMM yyyy').format(end)}';
  } else {
    range = '${DateFormat('d MMM yyyy').format(start)} – ${DateFormat('d MMM yyyy').format(end)}';
  }
  return '$range · ${days == 1 ? '1 day' : '$days days'}';
}

/// Outlined trip card: name and total, dates, cities, and a footer with the
/// number of expenses and how many still need a bill.
class TripCard extends ConsumerWidget {
  final Trip trip;
  final int? index;
  final bool showStatusBadge;
  final EdgeInsets? margin;

  const TripCard({
    super.key,
    required this.trip,
    this.index,
    this.showStatusBadge = false,
    this.margin,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expensesAsync = trip.id == null ? null : ref.watch(expensesProvider(trip.id!));
    final expenses = expensesAsync?.value;
    final total = expenses?.fold<double>(0, (sum, e) => sum + e.amount);
    final count = expenses?.length;
    final withoutBill = expenses?.where((e) => e.billPaths.isEmpty).length ?? 0;
    final secondary = AppDesign.textSecondaryOf(context);
    final warn = tripStatusColor(context, 'In-process');

    return Padding(
      padding: margin ?? const EdgeInsets.only(bottom: 16),
      child: Material(
        color: AppDesign.surfaceElevatedOf(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppDesign.borderOf(context)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => TripDetailsScreen(trip: trip)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        trip.name,
                        style: AppTextStyles.bodyLargeOf(context).copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 18,
                          height: 1.3,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Gap(12),
                    Text(
                      total == null ? '—' : formatInr(total),
                      style: AppTextStyles.bodyLargeOf(context).copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                        height: 1.3,
                        color: (total ?? 0) == 0 ? secondary : null,
                      ),
                    ),
                  ],
                ),
                const Gap(10),
                _infoLine(context, Icons.calendar_today_outlined,
                    formatTripDates(trip.startDate, trip.endDate)),
                if (trip.cities.isNotEmpty) ...[
                  const Gap(6),
                  _infoLine(context, Icons.place_outlined, trip.cities.join(', ')),
                ],
                const Gap(14),
                Divider(height: 1, thickness: 1, color: AppDesign.borderOf(context)),
                const Gap(12),
                Row(
                  children: [
                    Text(
                      count == null
                          ? 'Loading…'
                          : count == 0
                              ? 'No expenses yet'
                              : (count == 1 ? '1 expense' : '$count expenses'),
                      style: AppTextStyles.captionOf(context),
                    ),
                    if (withoutBill > 0) ...[
                      Text('  ·  ', style: AppTextStyles.captionOf(context)),
                      Flexible(
                        child: Text(
                          '$withoutBill without bill',
                          style: AppTextStyles.captionOf(context).copyWith(
                            color: warn,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    const Spacer(),
                    if (showStatusBadge) TripStatusPill(status: trip.status),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoLine(BuildContext context, IconData icon, String text) {
    final color = AppDesign.textSecondaryOf(context);
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const Gap(8),
        Expanded(
          child: Text(
            text,
            style: AppTextStyles.bodyMediumOf(context).copyWith(fontSize: 14, color: color),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class TripStatusPill extends StatelessWidget {
  final String status;
  const TripStatusPill({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = tripStatusColor(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(
        tripStatusLabel(status),
        style: AppTextStyles.captionOf(context).copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
