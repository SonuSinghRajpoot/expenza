import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../core/constants/expense_icons.dart';
import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../dashboard/trip_card.dart' show formatInr;
import 'breakdown_chart.dart';
import 'insight_expenses_screen.dart';
import 'insights_data.dart';
import '../../widgets/expense_icon.dart';

/// One category's sub-categories as a donut chart, for the same trips and
/// period as Insights. Tapping a sub-category lists its expenses.
class InsightSubHeadsScreen extends ConsumerWidget {
  final InsightScope scope;
  final String head;
  final DateTime? now;

  const InsightSubHeadsScreen({super.key, required this.scope, required this.head, this.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = now ?? DateTime.now();
    final all = ref.watch(allTripExpensesProvider).value ?? const <TripExpense>[];
    final inScope = all.where((te) => scope.includes(te, today)).toList();
    final summary = InsightSummary.of(inScope);
    final h = summary.heads.where((x) => x.head == head).firstOrNull;
    final color = getExpenseHeadColor(head);

    final scopeLine = [
      scope.tripIds == null ? 'All trips' : (scope.tripIds!.length == 1 ? '1 trip' : '${scope.tripIds!.length} trips'),
      scope.period.label(today),
    ].join(' · ');

    return Scaffold(
      backgroundColor: AppDesign.surfaceOf(context),
      appBar: AppBar(
        title: Text(head, style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: AppDesign.surfaceOf(context),
        surfaceTintColor: Colors.transparent,
      ),
      body: h == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'No $head expenses here any more.',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodyMediumOf(context).copyWith(color: AppDesign.textSecondaryOf(context)),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppDesign.screenHorizontalPadding,
                4,
                AppDesign.screenHorizontalPadding,
                32,
              ),
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
                      child: Center(child: ExpenseIcon(head: head, color: color, size: 24)),
                    ),
                    const Gap(16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            formatInr(h.amount),
                            style: AppTextStyles.headline1Of(
                              context,
                            ).copyWith(fontSize: 26, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '${formatShare(summary.total == 0 ? 0 : h.amount / summary.total)} of all spending'
                            ' · $scopeLine',
                            style: AppTextStyles.bodyMediumOf(
                              context,
                            ).copyWith(fontSize: 13, color: AppDesign.textSecondaryOf(context)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Gap(24),
                Padding(
                  padding: const EdgeInsets.only(left: 16, bottom: 8),
                  child: Semantics(
                    header: true,
                    child: Text(
                      'By sub-category',
                      style: AppTextStyles.bodyMediumOf(
                        context,
                      ).copyWith(fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.primary),
                    ),
                  ),
                ),
                Builder(
                  builder: (context) {
                    final subs = h.subHeads;
                    final colors = subCategoryColors(color, [for (final x in subs) x.name]);
                    return BreakdownCard(
                      total: h.amount,
                      centerLabel: head,
                      items: [
                        for (var i = 0; i < subs.length; i++)
                          BreakdownItem(
                            label: subs[i].name,
                            amount: subs[i].amount,
                            count: subs[i].count,
                            color: colors[i],
                            iconHead: head,
                            iconSubHead: subs[i].name == otherSubHead ? null : subs[i].name,
                          ),
                      ],
                      onOpen: (i) => _openExpenses(context, subs[i].name),
                    );
                  },
                ),
                const Gap(12),
                Center(
                  child: TextButton.icon(
                    onPressed: () => _openExpenses(context, null),
                    icon: const Icon(Icons.list_alt_outlined, size: 18),
                    label: Text('All ${h.count} $head ${h.count == 1 ? 'expense' : 'expenses'}'),
                  ),
                ),
              ],
            ),
    );
  }

  void _openExpenses(BuildContext context, String? subHead) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => InsightExpensesScreen(scope: scope, head: head, subHead: subHead, now: now),
      ),
    );
  }
}
