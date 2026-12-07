import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../core/constants/expense_icons.dart';
import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../../models/expense.dart';
import '../../models/trip.dart';
import '../dashboard/trip_card.dart' show formatInr, TripStatusPill;
import '../expense_form/expense_detail_view.dart';
import '../expense_form/expense_form.dart';
import '../trip_details/widgets/trip_list_items.dart';
import 'insights_data.dart';
import '../../widgets/expense_icon.dart';

/// The expenses behind one category (or sub-category) in Insights, grouped
/// by trip, newest first. Tapping one opens its details.
class InsightExpensesScreen extends ConsumerWidget {
  final InsightScope scope;
  final String head;

  /// Null for every expense of [head].
  final String? subHead;
  final DateTime? now;

  const InsightExpensesScreen({super.key, required this.scope, required this.head, this.subHead, this.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = now ?? DateTime.now();
    final all = ref.watch(allTripExpensesProvider).value ?? const <TripExpense>[];
    final items = all
        .where(
          (te) =>
              scope.includes(te, today) &&
              te.expense.head == head &&
              (subHead == null || subHeadOf(te.expense) == subHead),
        )
        .toList();
    final total = items.fold<double>(0, (s, te) => s + te.expense.amount);

    // Group by trip: most recent trip first, newest expense first.
    final byTrip = <int?, List<TripExpense>>{};
    for (final te in items) {
      byTrip.putIfAbsent(te.trip.id, () => []).add(te);
    }
    final groups = byTrip.values.toList()..sort((a, b) => b.first.trip.startDate.compareTo(a.first.trip.startDate));
    for (final g in groups) {
      g.sort((a, b) => b.expense.startDate.compareTo(a.expense.startDate));
    }

    final title = subHead == null ? head : subHead!;
    final scopeLine = [
      if (subHead != null) head,
      scope.tripIds == null ? 'All trips' : (scope.tripIds!.length == 1 ? '1 trip' : '${scope.tripIds!.length} trips'),
      scope.period.label(today),
    ].join(' · ');

    return Scaffold(
      backgroundColor: AppDesign.surfaceOf(context),
      appBar: AppBar(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: AppDesign.surfaceOf(context),
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppDesign.screenHorizontalPadding, 4, AppDesign.screenHorizontalPadding, 32),
        children: [
          _header(context, title, scopeLine, total, items.length),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 48),
              child: Text(
                'No expenses left here.',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMediumOf(context).copyWith(color: AppDesign.textSecondaryOf(context)),
              ),
            ),
          for (final g in groups) ..._tripGroup(context, g),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, String title, String scopeLine, double total, int count) {
    final color = getExpenseHeadColor(head);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Center(child: ExpenseIcon(head: head, subHead: subHead, color: color, size: 24)),
          ),
          const Gap(16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatInr(total),
                  style: AppTextStyles.headline1Of(context).copyWith(fontSize: 26, fontWeight: FontWeight.w700),
                ),
                Text(
                  '$count ${count == 1 ? 'expense' : 'expenses'} · $scopeLine',
                  style: AppTextStyles.bodyMediumOf(
                    context,
                  ).copyWith(fontSize: 13, color: AppDesign.textSecondaryOf(context)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _tripGroup(BuildContext context, List<TripExpense> g) {
    final trip = g.first.trip;
    final sum = g.fold<double>(0, (s, te) => s + te.expense.amount);
    final style = AppTextStyles.bodyMediumOf(
      context,
    ).copyWith(fontWeight: FontWeight.w600, color: AppDesign.textSecondaryOf(context));
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(trip.name, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  if (trip.status != 'Active') ...[const Gap(8), TripStatusPill(status: trip.status)],
                ],
              ),
            ),
            const Gap(12),
            Text(formatInr(sum), style: style),
          ],
        ),
      ),
      for (var i = 0; i < g.length; i++)
        ExpenseListItemWidget(
          expense: g[i].expense,
          isFirst: i == 0,
          isLast: i == g.length - 1,
          showDate: true,
          onTap: () => _open(context, trip, g[i].expense),
        ),
    ];
  }

  Future<void> _open(BuildContext context, Trip trip, Expense expense) async {
    final edit = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ExpenseDetailViewScreen(expense: expense, trip: trip),
      ),
    );
    if (edit == true && trip.status == 'Active' && context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ExpenseFormScreen(tripId: trip.id!, expense: expense),
        ),
      );
    }
  }
}
