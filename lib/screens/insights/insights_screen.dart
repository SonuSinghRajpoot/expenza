import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../core/constants/expense_icons.dart';
import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../../models/trip.dart';
import '../../providers/trip_provider.dart';
import '../../widgets/date_range_sheet.dart';
import '../dashboard/trip_card.dart' show formatInr, tripStatusColor, tripStatusLabel, formatTripDates;
import '../profile/settings_widgets.dart';
import 'insight_expenses_screen.dart';
import 'insights_data.dart';

/// Spending across trips by category and sub-category, for all trips or a
/// chosen set, over a chosen period.
class InsightsScreen extends ConsumerStatefulWidget {
  /// For tests: a fixed "today".
  final DateTime? now;

  const InsightsScreen({super.key, this.now});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  InsightScope _scope = const InsightScope();
  final Set<String> _expanded = {};

  DateTime get _now => widget.now ?? DateTime.now();

  @override
  Widget build(BuildContext context) {
    final trips = ref.watch(tripListProvider).value ?? const <Trip>[];
    final all = ref.watch(allTripExpensesProvider);
    final loading = ref.watch(allTripExpensesLoadingProvider);

    // Drop trips that were deleted since they were picked.
    final ids = _scope.tripIds;
    if (ids != null) {
      final existing = trips.map((t) => t.id).toSet();
      if (!ids.every(existing.contains)) {
        _scope = _scope.copyWith(tripIds: ids.where(existing.contains).toSet());
      }
    }

    final items = (all.value ?? const <TripExpense>[]).where((te) => _scope.includes(te, _now)).toList();
    final summary = InsightSummary.of(items);

    return Scaffold(
      backgroundColor: AppDesign.surfaceOf(context),
      body: CustomScrollView(
        slivers: [
          SliverAppBar.large(
            title: const Text('Insights', style: TextStyle(fontWeight: FontWeight.w600)),
            backgroundColor: AppDesign.surfaceOf(context),
            surfaceTintColor: Colors.transparent,
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppDesign.screenHorizontalPadding,
              0,
              AppDesign.screenHorizontalPadding,
              32,
            ),
            sliver: SliverList.list(
              children: [
                _scopeChips(context, trips),
                const Gap(16),
                if (loading)
                  const Padding(
                    padding: EdgeInsets.only(top: 64),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (all.hasError)
                  _message(context, Icons.error_outline, "Couldn't load expenses", 'Please try again.')
                else if (trips.isEmpty || (all.value ?? const []).isEmpty)
                  _message(
                    context,
                    Icons.insights_outlined,
                    'Nothing to analyse yet',
                    'Add expenses to your trips and see where the money goes, by category and sub-category.',
                  )
                else if (summary.isEmpty)
                  _message(
                    context,
                    Icons.filter_alt_off_outlined,
                    'No expenses here',
                    'There are no expenses for these trips in ${_scope.period.label(_now).toLowerCase() == 'all time' ? 'any period' : _scope.period.label(_now)}.',
                    action: TextButton(
                      onPressed: () => setState(() => _scope = const InsightScope()),
                      child: const Text('Show all trips, all time'),
                    ),
                  )
                else ...[
                  _summaryCard(context, summary),
                  const Gap(24),
                  _sectionHeader(context, 'By category'),
                  _categories(context, summary),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- scope

  String _tripsLabel(List<Trip> trips) {
    final ids = _scope.tripIds;
    if (ids == null) return 'All trips';
    if (ids.length == 1) {
      final t = trips.where((t) => t.id == ids.first).firstOrNull;
      return t?.name ?? '1 trip';
    }
    return '${ids.length} trips';
  }

  Widget _scopeChips(BuildContext context, List<Trip> trips) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _ScopeChip(
          icon: Icons.luggage_outlined,
          label: _tripsLabel(trips),
          active: _scope.tripIds != null,
          tooltip: 'Choose trips',
          onTap: () async {
            final picked = await showTripPickerSheet(context, trips: trips, selected: _scope.tripIds);
            if (picked == null || !mounted) return;
            setState(
              () => _scope = picked.all ? _scope.copyWith(allTrips: true) : _scope.copyWith(tripIds: picked.ids),
            );
          },
        ),
        _ScopeChip(
          icon: Icons.calendar_today_outlined,
          label: _scope.period.label(_now),
          active: _scope.period.kind != InsightPeriodKind.allTime,
          tooltip: 'Choose period',
          onTap: () async {
            final picked = await showPeriodSheet(context, current: _scope.period, now: _now);
            if (picked == null || !mounted) return;
            setState(() => _scope = _scope.copyWith(period: picked));
          },
        ),
      ],
    );
  }

  // -------------------------------------------------------------- summary

  Widget _summaryCard(BuildContext context, InsightSummary s) {
    final warn = tripStatusColor(context, 'In-process');
    final range = _scope.period.range(_now);
    return OutlinedCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Total spent', style: AppTextStyles.captionOf(context)),
          const Gap(2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatInr(s.total),
              style: AppTextStyles.headline1Of(context).copyWith(fontSize: 32, fontWeight: FontWeight.w700),
            ),
          ),
          if (range != null && _scope.period.kind != InsightPeriodKind.custom)
            Text(
              InsightPeriod.formatRange(range),
              style: AppTextStyles.bodyMediumOf(
                context,
              ).copyWith(fontSize: 13, color: AppDesign.textSecondaryOf(context)),
            ),
          const Gap(16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Stat(label: 'Expenses', value: '${s.expenseCount}'),
              ),
              Expanded(
                child: _Stat(label: 'Trips', value: '${s.tripCount}'),
              ),
              Expanded(
                child: _Stat(
                  label: 'Per day',
                  value: formatInr(s.perDay),
                  detail: s.dayCount == 1 ? 'over 1 day' : 'over ${s.dayCount} days',
                ),
              ),
            ],
          ),
          if (s.withoutBillCount > 0) ...[
            const Gap(14),
            Divider(height: 1, thickness: 1, color: AppDesign.borderOf(context)),
            const Gap(12),
            Row(
              children: [
                Icon(Icons.receipt_long_outlined, size: 18, color: warn),
                const Gap(8),
                Expanded(
                  child: Text(
                    '${formatInr(s.withoutBillAmount)} in ${s.withoutBillCount} '
                    '${s.withoutBillCount == 1 ? 'expense' : 'expenses'} without bill',
                    style: AppTextStyles.bodyMediumOf(
                      context,
                    ).copyWith(fontSize: 14, color: warn, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ----------------------------------------------------------- categories

  Widget _sectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, bottom: 8),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: AppTextStyles.bodyMediumOf(
            context,
          ).copyWith(fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.primary),
        ),
      ),
    );
  }

  Widget _categories(BuildContext context, InsightSummary s) {
    final border = AppDesign.borderOf(context);
    final rows = <Widget>[];
    for (var i = 0; i < s.heads.length; i++) {
      final h = s.heads[i];
      final open = _expanded.contains(h.head);
      final color = getExpenseHeadColor(h.head);
      if (i > 0) rows.add(Divider(height: 1, thickness: 1, indent: 68, color: border));
      rows.add(
        _CategoryRow(
          icon: getExpenseIcon(h.head, null),
          color: color,
          title: h.head,
          amount: h.amount,
          share: s.total == 0 ? 0 : h.amount / s.total,
          count: h.count,
          expanded: open,
          onTap: () => setState(() => open ? _expanded.remove(h.head) : _expanded.add(h.head)),
        ),
      );
      rows.add(
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !open
              ? const SizedBox(width: double.infinity)
              : Column(
                  children: [
                    for (final sub in h.subHeads)
                      _SubCategoryRow(
                        icon: getExpenseIcon(h.head, sub.name == otherSubHead ? null : sub.name),
                        color: color,
                        title: sub.name,
                        amount: sub.amount,
                        share: h.amount == 0 ? 0 : sub.amount / h.amount,
                        count: sub.count,
                        onTap: () => _openExpenses(h.head, sub.name),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(60, 0, 16, 8),
                        child: TextButton.icon(
                          onPressed: () => _openExpenses(h.head, null),
                          icon: const Icon(Icons.list_alt_outlined, size: 18),
                          label: Text('All ${h.count} ${h.head} ${h.count == 1 ? 'expense' : 'expenses'}'),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      );
    }
    return Material(
      color: AppDesign.surfaceElevatedOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: rows),
    );
  }

  void _openExpenses(String head, String? subHead) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => InsightExpensesScreen(scope: _scope, head: head, subHead: subHead, now: _now),
      ),
    );
  }

  Widget _message(BuildContext context, IconData icon, String title, String body, {Widget? action}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 0),
      child: Column(
        children: [
          Icon(icon, size: 48, color: Theme.of(context).colorScheme.primary),
          const Gap(16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyLargeOf(context).copyWith(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const Gap(8),
          Text(
            body,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMediumOf(context).copyWith(color: AppDesign.textSecondaryOf(context)),
          ),
          if (action != null) ...[const Gap(12), action],
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ widgets

class _ScopeChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;

  const _ScopeChip({
    required this.icon,
    required this.label,
    required this.active,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = active ? scheme.onSecondaryContainer : AppDesign.textPrimaryOf(context);
    return Semantics(
      button: true,
      label: '$tooltip. Now: $label',
      excludeSemantics: true,
      child: Material(
        color: active ? scheme.secondaryContainer : AppDesign.surfaceElevatedOf(context),
        shape: StadiumBorder(side: BorderSide(color: active ? Colors.transparent : AppDesign.borderOf(context))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40, maxWidth: 260),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: fg),
                  const Gap(8),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMediumOf(
                        context,
                      ).copyWith(fontSize: 14, fontWeight: FontWeight.w500, color: fg),
                    ),
                  ),
                  const Gap(4),
                  Icon(Icons.arrow_drop_down, size: 20, color: fg),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final String? detail;

  const _Stat({required this.label, required this.value, this.detail});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.captionOf(context)),
        const Gap(2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: AppTextStyles.bodyLargeOf(context).copyWith(fontSize: 18, fontWeight: FontWeight.w600),
          ),
        ),
        if (detail != null) Text(detail!, style: AppTextStyles.captionOf(context)),
      ],
    );
  }
}

/// Rounded share bar on a faint track.
class ShareBar extends StatelessWidget {
  final double fraction;
  final Color color;
  final double height;

  const ShareBar({super.key, required this.fraction, required this.color, this.height = 6});

  @override
  Widget build(BuildContext context) {
    final f = fraction.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: color.withValues(alpha: 0.14))),
            FractionallySizedBox(
              widthFactor: f == 0 ? 0 : f.clamp(0.02, 1.0),
              heightFactor: 1,
              child: ColoredBox(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

String _percent(double share) {
  final p = share * 100;
  if (p > 0 && p < 1) return '<1%';
  return '${p.round()}%';
}

class _CategoryRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final double amount;
  final double share;
  final int count;
  final bool expanded;
  final VoidCallback onTap;

  const _CategoryRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.amount,
    required this.share,
    required this.count,
    required this.expanded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      expanded: expanded,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
                child: Icon(icon, color: color, size: 20),
              ),
              const Gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodyLargeOf(
                              context,
                            ).copyWith(fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const Gap(8),
                        Text(
                          formatInr(amount),
                          style: AppTextStyles.bodyLargeOf(context).copyWith(fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const Gap(8),
                    ShareBar(fraction: share, color: color),
                    const Gap(6),
                    Text(
                      '${_percent(share)} · $count ${count == 1 ? 'expense' : 'expenses'}',
                      style: AppTextStyles.captionOf(context),
                    ),
                  ],
                ),
              ),
              const Gap(4),
              AnimatedRotation(
                turns: expanded ? 0.5 : 0,
                duration: const Duration(milliseconds: 220),
                child: Icon(Icons.expand_more, color: AppDesign.textTertiaryOf(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubCategoryRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final double amount;
  final double share;
  final int count;
  final VoidCallback onTap;

  const _SubCategoryRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.amount,
    required this.share,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final secondary = AppDesign.textSecondaryOf(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(68, 8, 12, 8),
        child: Row(
          children: [
            Icon(icon, size: 18, color: secondary),
            const Gap(10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodyMediumOf(
                            context,
                          ).copyWith(fontSize: 14, fontWeight: FontWeight.w500),
                        ),
                      ),
                      const Gap(8),
                      Text(
                        formatInr(amount),
                        style: AppTextStyles.bodyMediumOf(context).copyWith(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const Gap(6),
                  ShareBar(fraction: share, color: color.withValues(alpha: 0.75), height: 4),
                  const Gap(4),
                  Text(
                    '${_percent(share)} · $count ${count == 1 ? 'expense' : 'expenses'}',
                    style: AppTextStyles.captionOf(context),
                  ),
                ],
              ),
            ),
            const Gap(4),
            Icon(Icons.chevron_right, size: 20, color: AppDesign.textTertiaryOf(context)),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- pickers

/// Result of the trip picker: all trips, or a set of trip ids.
typedef TripPick = ({bool all, Set<int> ids});

/// Bottom sheet to pick one or more trips, grouped by status.
Future<TripPick?> showTripPickerSheet(BuildContext context, {required List<Trip> trips, required Set<int>? selected}) {
  return showModalBottomSheet<TripPick>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _TripPickerSheet(trips: trips, selected: selected),
  );
}

class _TripPickerSheet extends StatefulWidget {
  final List<Trip> trips;
  final Set<int>? selected;

  const _TripPickerSheet({required this.trips, required this.selected});

  @override
  State<_TripPickerSheet> createState() => _TripPickerSheetState();
}

class _TripPickerSheetState extends State<_TripPickerSheet> {
  late final Set<int> _ids = widget.selected?.toSet() ?? widget.trips.map((t) => t.id).whereType<int>().toSet();

  bool get _allSelected => _ids.length == widget.trips.where((t) => t.id != null).length;

  @override
  Widget build(BuildContext context) {
    const groups = ['Active', 'In-process', 'Settled'];
    final byStatus = {
      for (final g in groups)
        g: widget.trips.where((t) => t.id != null && t.status == g).toList()
          ..sort((a, b) => b.startDate.compareTo(a.startDate)),
    };
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              'Choose trips',
              style: AppTextStyles.headline2Of(context).copyWith(fontSize: 22, fontWeight: FontWeight.w600),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                CheckboxListTile(
                  value: _allSelected ? true : (_ids.isEmpty ? false : null),
                  tristate: true,
                  onChanged: (_) => setState(() {
                    if (_allSelected) {
                      _ids.clear();
                    } else {
                      _ids.addAll(widget.trips.map((t) => t.id).whereType<int>());
                    }
                  }),
                  title: const Text('All trips', style: TextStyle(fontWeight: FontWeight.w600)),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                for (final g in groups)
                  if (byStatus[g]!.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
                      child: Text(
                        tripStatusLabel(g),
                        style: AppTextStyles.bodyMediumOf(
                          context,
                        ).copyWith(fontWeight: FontWeight.w600, color: tripStatusColor(context, g)),
                      ),
                    ),
                    for (final t in byStatus[g]!)
                      CheckboxListTile(
                        value: _ids.contains(t.id),
                        onChanged: (v) => setState(() => v == true ? _ids.add(t.id!) : _ids.remove(t.id)),
                        title: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(formatTripDates(t.startDate, t.endDate)),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                  ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    child: const Text('Cancel'),
                  ),
                ),
                const Gap(12),
                Expanded(
                  child: FilledButton(
                    onPressed: _ids.isEmpty
                        ? null
                        : () => Navigator.pop<TripPick>(context, (all: _allSelected, ids: _ids.toSet())),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    child: Text(
                      _ids.isEmpty
                          ? 'Pick a trip'
                          : _allSelected
                          ? 'Show all trips'
                          : 'Show ${_ids.length} ${_ids.length == 1 ? 'trip' : 'trips'}',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet to pick the period; "Custom range" opens the date-range
/// sheet.
Future<InsightPeriod?> showPeriodSheet(
  BuildContext context, {
  required InsightPeriod current,
  required DateTime now,
}) async {
  final choice = await showModalBottomSheet<InsightPeriodKind>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) {
      String sub(InsightPeriodKind k) {
        final r = InsightPeriod(k).range(now);
        return r == null ? 'Every expense' : InsightPeriod.formatRange(r);
      }

      Widget tile(InsightPeriodKind k, String title, {String? subtitle}) => RadioListTile<InsightPeriodKind>(
        value: k,
        title: Text(title),
        subtitle: Text(subtitle ?? sub(k)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      );

      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  'Period',
                  style: AppTextStyles.headline2Of(ctx).copyWith(fontSize: 22, fontWeight: FontWeight.w600),
                ),
              ),
              RadioGroup<InsightPeriodKind>(
                groupValue: current.kind,
                onChanged: (k) => Navigator.pop(ctx, k),
                child: Column(
                  children: [
                    tile(InsightPeriodKind.allTime, 'All time'),
                    tile(InsightPeriodKind.thisMonth, 'This month'),
                    tile(InsightPeriodKind.thisQuarter, 'This quarter'),
                    tile(InsightPeriodKind.financialYear, 'This financial year'),
                    tile(
                      InsightPeriodKind.custom,
                      'Custom range',
                      subtitle: current.kind == InsightPeriodKind.custom
                          ? InsightPeriod.formatRange(current.customRange!)
                          : 'Pick start and end dates',
                    ),
                  ],
                ),
              ),
              const Gap(8),
            ],
          ),
        ),
      );
    },
  );
  if (choice == null || !context.mounted) return null;
  if (choice != InsightPeriodKind.custom) return InsightPeriod(choice);
  final range = await showDateRangeSheet(
    context,
    firstDate: DateTime(2020),
    lastDate: DateTime(now.year + 1, 12, 31),
    initialRange: current.customRange ?? InsightPeriod(InsightPeriodKind.thisMonth).range(now),
    title: 'Custom period',
  );
  if (range == null) return null;
  return InsightPeriod(InsightPeriodKind.custom, range);
}
