
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';

import '../../models/trip.dart';
import '../../models/expense.dart';
import '../../models/advance.dart';
import '../../providers/trip_provider.dart';
import '../../providers/user_provider.dart';
import '../../core/services/export_service.dart';
import '../../core/services/export_notification_service.dart';

import '../dashboard/widgets/trip_form_sheet.dart';
import '../expense_form/expense_form.dart';
import '../../widgets/share_sheets.dart';
import '../expense_form/expense_detail_view.dart';
import '../../services/gemini_service.dart';
import '../../providers/gemini_provider.dart';
import '../../core/utils/image_utils.dart';
import '../../core/constants/expense_constants.dart';
import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';

import '../../core/services/error_handler.dart';
import '../../core/utils/permission_utils.dart';
import '../../widgets/shimmer_loading.dart';
import 'widgets/trip_list_items.dart';
import '../dashboard/trip_card.dart';
import '../profile/profile_details_screen.dart';
import '../profile/settings_widgets.dart';
import '../../core/services/pdf_import.dart';
import '../../widgets/progress_dialog.dart';

class TripDetailsScreen extends ConsumerStatefulWidget {
  final Trip trip;
  const TripDetailsScreen({super.key, required this.trip});

  @override
  ConsumerState<TripDetailsScreen> createState() => _TripDetailsScreenState();
}

class _TripDetailsScreenState extends ConsumerState<TripDetailsScreen> {
  late Trip _trip;

  @override
  void initState() {
    super.initState();
    _trip = widget.trip;
    _scroll.addListener(_onScroll);
  }

  final ScrollController _scroll = ScrollController();
  bool _fabExtended = true;

  /// Show only expenses that still need a bill (from the readiness line).
  bool _onlyWithoutBill = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final extended = !_scroll.hasClients || _scroll.offset < 24;
    if (extended != _fabExtended) setState(() => _fabExtended = extended);
  }

  @override
  Widget build(BuildContext context) {
    final expensesAsync = ref.watch(expensesProvider(_trip.id!));
    final advancesAsync = ref.watch(advancesProvider(_trip.id!));
    final expenses = expensesAsync.value;
    final advances = advancesAsync.value ?? const <Advance>[];
    final isActive = _trip.status == 'Active';
    final withoutBill = expenses?.where((e) => e.billPaths.isEmpty).length ?? 0;
    if (withoutBill == 0 && _onlyWithoutBill) _onlyWithoutBill = false;

    return Scaffold(
      backgroundColor: AppDesign.surfaceOf(context),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(expensesProvider(_trip.id!).future),
        child: CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverAppBar.large(
              title: Text(
                _trip.name,
                style: const TextStyle(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              backgroundColor: AppDesign.surfaceOf(context),
              surfaceTintColor: Colors.transparent,
              actions: [_overflowMenu(context, expensesAsync)],
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppDesign.screenHorizontalPadding),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _tripMeta(context),
                    const Gap(16),
                    _actionButtons(context, expenses ?? const []),
                    if (!isActive) ...[const Gap(16), _statusInfoCard(context)],
                    const Gap(16),
                    _summaryCard(context, expenses, advances),
                    if (isActive && withoutBill > 0) ...[
                      const Gap(8),
                      _readinessLine(context, withoutBill),
                    ],
                  ],
                ),
              ),
            ),
            ...expensesAsync.when(
              data: (expenses) => _expenseSlivers(context, expenses, advances),
              loading: () => [
                const SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: AppDesign.screenHorizontalPadding),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate.fixed([
                      ExpenseCardSkeleton(),
                      ExpenseCardSkeleton(),
                      ExpenseCardSkeleton(),
                    ]),
                  ),
                ),
              ],
              error: (err, _) => [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: Text(ErrorHandler.getUserFriendlyMessage(err))),
                ),
              ],
            ),
            const SliverGap(96), // room for the Add expense button
          ],
        ),
      ),
      floatingActionButton: isActive
          ? FloatingActionButton.extended(
              onPressed: () => _navigateToAddExpense(context),
              isExtended: _fabExtended,
              tooltip: 'Add expense',
              icon: const Icon(Icons.add),
              label: const Text('Add expense'),
            )
          : null,
    );
  }

  // ---------------------------------------------------------------------------
  // Header

  Widget _tripMeta(BuildContext context) {
    final secondary = AppDesign.textSecondaryOf(context);
    final style = AppTextStyles.bodyMediumOf(context).copyWith(color: secondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            TripStatusPill(status: _trip.status),
            const Gap(8),
            Expanded(
              child: Text(
                formatTripDates(_trip.startDate, _trip.endDate),
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        if (_trip.cities.isNotEmpty) ...[
          const Gap(6),
          Row(
            children: [
              Icon(Icons.place_outlined, size: 16, color: secondary),
              const Gap(6),
              Expanded(
                child: Text(
                  _trip.cities.join(', '),
                  style: style,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _overflowMenu(BuildContext context, AsyncValue<List<Expense>> expensesAsync) {
    final canDelete = _canDeleteTrip(expensesAsync);
    return PopupMenuButton<String>(
      tooltip: 'More options',
      icon: const Icon(Icons.more_vert),
      onSelected: (value) {
        switch (value) {
          case 'EDIT':
            _showEditDialog(context);
          case 'STATUS':
            _changeStatus(context);
          case 'DELETE':
            _showDeleteTripConfirmation(context);
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(
          value: 'EDIT',
          child: ListTile(
            leading: Icon(Icons.edit_outlined),
            title: Text('Edit trip'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        const PopupMenuItem(
          value: 'STATUS',
          child: ListTile(
            leading: Icon(Icons.swap_horiz),
            title: Text('Change status'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        if (canDelete)
          PopupMenuItem(
            value: 'DELETE',
            child: ListTile(
              leading: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
              title: Text(
                'Delete trip',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              contentPadding: EdgeInsets.zero,
            ),
          ),
      ],
    );
  }

  /// Main actions, visible: what the trip needs next for its status.
  Widget _actionButtons(BuildContext context, List<Expense> expenses) {
    const height = Size.fromHeight(48);
    final export = FilledButton.tonalIcon(
      onPressed: () => _showExportSheet(context, expenses),
      icon: const Icon(Icons.file_download_outlined),
      label: const Text('Export'),
      style: FilledButton.styleFrom(minimumSize: height),
    );
    switch (_trip.status) {
      case 'Active':
        return Row(
          children: [
            Expanded(child: export),
            const Gap(12),
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _submitTrip(context, expenses),
                icon: const Icon(Icons.send_outlined),
                label: const Text('Submit trip'),
                style: FilledButton.styleFrom(minimumSize: height),
              ),
            ),
          ],
        );
      case 'In-process':
        return Row(
          children: [
            Expanded(child: export),
            const Gap(12),
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _markSettled(context),
                icon: const Icon(Icons.task_alt),
                label: const Text('Mark settled'),
                style: FilledButton.styleFrom(minimumSize: height),
              ),
            ),
          ],
        );
      default:
        return export;
    }
  }

  /// Submitted / Settled explanation with the next possible step.
  Widget _statusInfoCard(BuildContext context) {
    final submitted = _trip.submittedAt == null
        ? null
        : DateFormat('d MMM yyyy').format(_trip.submittedAt!);
    final settled = _trip.status == 'Settled';
    final color = tripStatusColor(context, _trip.status);
    final title = settled
        ? 'Settled'
        : (submitted != null ? 'Submitted on $submitted' : 'Submitted');
    final body = settled
        ? (submitted != null
            ? 'Submitted on $submitted and reimbursed. Nothing left to do.'
            : 'Reimbursed. Nothing left to do.')
        : 'Waiting for reimbursement. Reopen the trip to add or change expenses.';
    return OutlinedCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(settled ? Icons.verified_outlined : Icons.schedule, color: color),
          const Gap(16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.bodyLargeOf(context).copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
                const Gap(2),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    body,
                    style: AppTextStyles.bodyMediumOf(context).copyWith(
                      color: AppDesign.textSecondaryOf(context),
                    ),
                  ),
                ),
                if (!settled)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => _showReopenDialog(context),
                      child: const Text('Reopen'),
                    ),
                  )
                else
                  const Gap(8),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Summary and readiness

  Widget _summaryCard(BuildContext context, List<Expense>? expenses, List<Advance> advances) {
    final spent = expenses?.fold<double>(0, (s, e) => s + e.amount);
    final advanced = advances.fold<double>(0, (s, a) => s + a.amount);
    final isActive = _trip.status == 'Active';
    final count = expenses?.length ?? 0;
    final showAdvances = advances.isNotEmpty || isActive;
    final balance = (spent ?? 0) - advanced;
    final green = tripStatusColor(context, 'Settled');

    final items = <Widget>[
      _SummaryStat(
        label: 'Spent',
        value: spent == null ? '—' : formatInr(spent),
        detail: count == 1 ? '1 expense' : '$count expenses',
        color: Theme.of(context).colorScheme.primary,
      ),
      if (showAdvances)
        _SummaryStat(
          label: 'Advances',
          value: formatInr(advanced),
          detail: advances.length == 1 ? '1 received' : '${advances.length} received',
          action: isActive
              ? TextButton.icon(
                  onPressed: () => _showAddAdvanceDialog(context),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(48, 36),
                    visualDensity: VisualDensity.compact,
                    alignment: Alignment.centerLeft,
                  ),
                )
              : null,
        ),
      if (advances.isNotEmpty)
        _SummaryStat(
          label: balance >= 0 ? 'Due to you' : 'You owe',
          value: formatInr(balance.abs()),
          detail: balance == 0 ? 'Settled up' : 'After advances',
          color: balance >= 0 ? green : Theme.of(context).colorScheme.error,
        ),
    ];

    return OutlinedCard(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: i == 0
                  ? items[i]
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(left: BorderSide(color: AppDesign.borderOf(context))),
                      ),
                      child: items[i],
                    ),
            ),
        ],
      ),
    );
  }

  Widget _readinessLine(BuildContext context, int withoutBill) {
    final warn = tripStatusColor(context, 'In-process');
    return Material(
      color: warn.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _onlyWithoutBill = !_onlyWithoutBill),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(
            children: [
              Icon(Icons.receipt_long_outlined, size: 20, color: warn),
              const Gap(12),
              Expanded(
                child: Text(
                  withoutBill == 1 ? '1 expense without bill' : '$withoutBill expenses without bill',
                  style: AppTextStyles.bodyMediumOf(context).copyWith(
                    color: warn,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                _onlyWithoutBill ? 'Show all' : 'Show',
                style: AppTextStyles.bodyMediumOf(context).copyWith(
                  color: warn,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Lists

  Widget _sectionHeader(BuildContext context, String title, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDesign.screenHorizontalPadding + 16,
        24,
        AppDesign.screenHorizontalPadding,
        0,
      ),
      child: Row(
        children: [
          Expanded(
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
          ?trailing,
        ],
      ),
    );
  }

  List<Widget> _expenseSlivers(
    BuildContext context,
    List<Expense> expenses,
    List<Advance> advances,
  ) {
    final isActive = _trip.status == 'Active';
    if (expenses.isEmpty && advances.isEmpty) return [_emptyState(context)];

    final shown = _onlyWithoutBill
        ? expenses.where((e) => e.billPaths.isEmpty).toList()
        : expenses;

    // Consecutive expenses on the same day form one group with a header.
    final groupStart = <int>[];
    final dayTotal = <int, double>{};
    for (var i = 0; i < shown.length; i++) {
      if (i == 0 || !DateUtils.isSameDay(shown[i].startDate, shown[i - 1].startDate)) {
        groupStart.add(i);
      }
      final g = groupStart.last;
      dayTotal[g] = (dayTotal[g] ?? 0) + shown[i].amount;
    }
    bool isFirst(int i) => groupStart.contains(i);
    bool isLast(int i) => i == shown.length - 1 || groupStart.contains(i + 1);

    Widget row(int i) {
      final e = shown[i];
      return ExpenseListItemWidget(
        key: ValueKey('expense_${e.id}'),
        expense: e,
        isFirst: isFirst(i),
        isLast: isLast(i),
        header: isFirst(i) ? DayHeader(date: e.startDate, total: dayTotal[i]!) : null,
        onTap: () => _navigateToExpenseDetail(context, e),
      );
    }

    final slivers = <Widget>[];
    if (shown.isNotEmpty) {
      slivers.add(SliverToBoxAdapter(
        child: _sectionHeader(
          context,
          'Expenses',
          trailing: _onlyWithoutBill
              ? InputChip(
                  label: const Text('Without bill'),
                  onDeleted: () => setState(() => _onlyWithoutBill = false),
                  deleteButtonTooltipMessage: 'Show all expenses',
                  visualDensity: VisualDensity.compact,
                )
              : null,
        ),
      ));
      const pad = EdgeInsets.symmetric(horizontal: AppDesign.screenHorizontalPadding);
      if (isActive && !_onlyWithoutBill) {
        // Long-press and drag to reorder (the order used in reports).
        slivers.add(SliverPadding(
          padding: pad,
          sliver: SliverReorderableList(
            itemCount: shown.length,
            onReorderItem: (oldIndex, newIndex) {
              final n = expenses.length;
              if (oldIndex >= n || oldIndex < 0) return;
              var newIdx = newIndex;
              if (newIdx >= n) newIdx = n - 1;
              if (newIdx < 0) newIdx = 0;
              final reordered = List<Expense>.from(expenses);
              final e = reordered.removeAt(oldIndex);
              reordered.insert(newIdx, e);
              ref.read(expensesProvider(_trip.id!).notifier).reorderExpenses(reordered);
            },
            itemBuilder: (context, i) => ReorderableDelayedDragStartListener(
              key: ValueKey('drag_${shown[i].id}'),
              index: i,
              child: row(i),
            ),
          ),
        ));
      } else {
        slivers.add(SliverPadding(
          padding: pad,
          sliver: SliverList.builder(itemCount: shown.length, itemBuilder: (_, i) => row(i)),
        ));
      }
    }

    if (advances.isNotEmpty && !_onlyWithoutBill) {
      final sorted = List<Advance>.from(advances)..sort((a, b) => b.date.compareTo(a.date));
      final total = sorted.fold<double>(0, (s, a) => s + a.amount);
      slivers.add(SliverToBoxAdapter(
        child: _sectionHeader(
          context,
          'Advances',
          trailing: Text(
            '+${formatInr(total)}',
            style: AppTextStyles.bodyMediumOf(context).copyWith(
              fontWeight: FontWeight.w600,
              color: AppDesign.textSecondaryOf(context),
            ),
          ),
        ),
      ));
      slivers.add(SliverPadding(
        padding: const EdgeInsets.fromLTRB(
          AppDesign.screenHorizontalPadding,
          8,
          AppDesign.screenHorizontalPadding,
          0,
        ),
        sliver: SliverList.builder(
          itemCount: sorted.length,
          itemBuilder: (_, i) => AdvanceListItemWidget(
            key: ValueKey('advance_${sorted[i].id}'),
            advance: sorted[i],
            isFirst: i == 0,
            isLast: i == sorted.length - 1,
            onTap: () => _showAdvanceDialog(context, sorted[i]),
          ),
        ),
      ));
    }
    return slivers;
  }

  Widget _emptyState(BuildContext context) {
    final isActive = _trip.status == 'Active';
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 32, 32, 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.receipt_long_outlined, size: 56, color: Theme.of(context).colorScheme.primary),
            const Gap(16),
            Text(
              'No expenses yet',
              style: AppTextStyles.headline2Of(context).copyWith(fontSize: 20),
            ),
            const Gap(8),
            Text(
              isActive
                  ? 'Scan a bill, share one to Expenza from another app, or enter it by hand.'
                  : 'This trip has no expenses or advances.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMediumOf(context).copyWith(
                color: AppDesign.textSecondaryOf(context),
              ),
            ),
            if (isActive) ...[
              const Gap(24),
              FilledButton.icon(
                onPressed: () => _navigateToAddExpense(context),
                icon: const Icon(Icons.add),
                label: const Text('Add expense'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Status changes and export

  Future<void> _refreshTrip() async {
    final trips = await ref.read(tripListProvider.future);
    final updated = trips.where((t) => t.id == _trip.id).firstOrNull;
    if (updated != null && mounted) setState(() => _trip = updated);
  }

  Future<void> _setStatus(BuildContext context, String status, String message) async {
    try {
      if (status == 'Active') {
        await ref.read(tripListProvider.notifier).reopenTrip(_trip.id!);
      } else {
        await ref.read(tripListProvider.notifier).updateTripStatus(_trip.id!, status);
      }
      await _refreshTrip();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (e) {
      if (context.mounted) ErrorHandler.showError(context, e);
    }
  }

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String body,
    required String action,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _submitTrip(BuildContext context, List<Expense> expenses) async {
    final withoutBill = expenses.where((e) => e.billPaths.isEmpty).length;
    final ok = await _confirm(
      context,
      title: 'Submit trip?',
      body: "You won't be able to add or change expenses until you reopen it. "
          'Export the Excel and PDF reports to send to your company.'
          '${withoutBill == 0 ? '' : withoutBill == 1 ? '\n\n1 expense has no bill.' : '\n\n$withoutBill expenses have no bill.'}',
      action: 'Submit',
    );
    if (ok && context.mounted) await _setStatus(context, 'In-process', 'Trip submitted');
  }

  Future<void> _markSettled(BuildContext context) async {
    final ok = await _confirm(
      context,
      title: 'Mark as settled?',
      body: 'Do this once your company has reimbursed you for this trip.',
      action: 'Mark settled',
    );
    if (ok && context.mounted) await _setStatus(context, 'Settled', 'Trip marked as settled');
  }

  /// Any status, including moving back (Material 3 confirmation dialog).
  Future<void> _changeStatus(BuildContext context) async {
    const options = ['Active', 'In-process', 'Settled'];
    var selected = _trip.status;
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Change status'),
          contentPadding: const EdgeInsets.only(top: 16, bottom: 8),
          content: RadioGroup<String>(
            groupValue: selected,
            onChanged: (v) {
              if (v != null) setDialogState(() => selected = v);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final s in options)
                  RadioListTile<String>(
                    value: s,
                    title: Text(tripStatusLabel(s)),
                    subtitle: Text(switch (s) {
                      'Active' => 'Add and change expenses',
                      'In-process' => 'Sent to your company, waiting for payment',
                      _ => 'Reimbursed',
                    }),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(ctx, selected), child: const Text('OK')),
          ],
        ),
      ),
    );
    if (picked == null || picked == _trip.status || !context.mounted) return;
    await _setStatus(context, picked, 'Status changed to ${tripStatusLabel(picked)}');
  }

  /// Excel or PDF, with a warning when the profile lacks report details.
  Future<void> _showExportSheet(BuildContext context, List<Expense> expenses) async {
    final profile = await ref.read(userProfileProvider.future);
    if (!context.mounted) return;
    final missing = missingReportDetails(profile);
    final withoutBill = expenses.where((e) => e.billPaths.isEmpty).length;
    final warn = tripStatusColor(context, 'In-process');

    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text('Export report', style: AppTextStyles.headline2Of(ctx)),
              ),
              if (missing.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Material(
                    color: warn.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your profile is missing ${missing.join(', ')}. '
                            'The report will leave these blank.',
                            style: AppTextStyles.bodyMediumOf(ctx).copyWith(color: warn),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () => Navigator.pop(ctx, 'PROFILE'),
                              child: const Text('Complete profile'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: const Icon(Icons.table_chart_outlined),
                title: const Text('Excel report'),
                subtitle: const Text('Expense sheet with summaries by head'),
                onTap: () => Navigator.pop(ctx, 'EXCEL'),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: const Text('PDF report'),
                subtitle: const Text('Printable report with the bills attached'),
                onTap: () => Navigator.pop(ctx, 'PDF'),
              ),
              if (withoutBill > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                  child: Text(
                    withoutBill == 1
                        ? '1 expense has no bill and will be listed without one.'
                        : '$withoutBill expenses have no bill and will be listed without one.',
                    style: AppTextStyles.bodyMediumOf(ctx).copyWith(
                      color: AppDesign.textSecondaryOf(ctx),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'PROFILE') {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ProfileDetailsScreen()),
      );
      return;
    }
    await _handleExport(context, choice);
  }

  bool _canDeleteTrip(AsyncValue<List<Expense>> expensesAsync) {
    return expensesAsync.maybeWhen(
      data: (expenses) => expenses.isEmpty,
      orElse: () => false,
    );
  }

  Future<void> _showDeleteTripConfirmation(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete trip?'),
        content: Text(
          'Are you sure you want to delete "${_trip.name}"? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        await ref.read(tripListProvider.notifier).deleteTrip(_trip.id!);
        if (context.mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Trip deleted successfully')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ErrorHandler.showError(context, e);
        }
      }
    }
  }

  Future<void> _showEditDialog(BuildContext context) async {
    final updatedTrip = await showTripFormSheet(context, trip: _trip);

    if (updatedTrip != null) {
      setState(() {
        _trip = updatedTrip;
      });
    }
  }

  Future<void> _handleExport(BuildContext context, String type) async {
    final expenses = ref.read(expensesProvider(_trip.id!)).value ?? [];
    final advances = ref.read(advancesProvider(_trip.id!)).value ?? [];

    try {
      if (type == 'EXCEL' || type == 'PDF') {
        // Explains, then asks for file access (in context, once per session).
        await PermissionUtils.ensureAllFilesAccess(context);
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Generating $type...'),
          duration: const Duration(seconds: 1),
        ),
      );

      // Fetch fresh user profile data from repository (not cached)
      final userRepository = ref.read(userRepositoryProvider);
      final userProfile = await userRepository.getUserProfile();

      final service = ExportService();
      String? filePath;
      String fileType;
      
      if (type == 'EXCEL') {
        fileType = 'Excel';
        filePath = await service.exportToExcel(_trip, expenses, userProfile: userProfile, advances: advances);
      } else if (type == 'PDF') {
        fileType = 'PDF';
        filePath = await service.exportToPdf(_trip, expenses, userProfile: userProfile);
      } else if (type == 'REOPEN') {
        if (context.mounted) {
          await _showReopenDialog(context);
        }
        return;
      } else {
        return;
      }

      // Show success message and notification (tap to open)
      if (context.mounted) {
        if (filePath != null) {
          final fileName = filePath.split(RegExp(r'[/\\]')).last;
          await ExportNotificationService().showExportReady(
            filePath: filePath,
            fileType: fileType,
          );
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$fileType saved. Tap the notification to open $fileName'),
              duration: const Duration(seconds: 3),
            ),
          );
        } else {
          // Web platform
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$fileType file downloaded successfully'),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Export failed: $e')));
      }
    }
  }

  Future<void> _showReopenDialog(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reopen trip?'),
        content: const Text(
          'This will allow you to add or edit expenses for this trip again. Submitting it again will update the submission date.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reopen'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        await ref.read(tripListProvider.notifier).reopenTrip(_trip.id!);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Trip reopened successfully')),
          );
          await _refreshTrip(); // stay here; the trip is Active again
        }
      } catch (e) {
        if (context.mounted) {
          ErrorHandler.showError(context, e);
        }
      }
    }
  }

  void _showAddAdvanceDialog(BuildContext context) {
    final amountController = TextEditingController();
    final dateController = TextEditingController();
    final notesController = TextEditingController();
    DateTime selectedDate = DateTime.now();
    final dateFormat = DateFormat('MMM dd, yyyy');

    dateController.text = dateFormat.format(selectedDate);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        // Keep the form and its buttons above the keyboard.
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Add advance',
                style: AppTextStyles.headline2Of(context),
              ),
              const Gap(24),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: amountController,
                        decoration: InputDecoration(
                          labelText: 'Amount (₹)',
                          hintText: 'Enter advance amount',
                          prefixIcon: const Icon(Icons.currency_rupee),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
                          ),
                        ),
                        keyboardType: TextInputType.number,
                        style: AppTextStyles.bodyMediumOf(context),
                      ),
                      const Gap(16),
                      TextField(
                        controller: dateController,
                        decoration: InputDecoration(
                          labelText: 'Date',
                          prefixIcon: const Icon(Icons.calendar_today),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
                          ),
                        ),
                        readOnly: true,
                        onTap: () async {
                          final pickedDate = await showDatePicker(
                            context: ctx,
                            initialDate: selectedDate,
                            firstDate: _trip.startDate.subtract(const Duration(days: 365)),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (pickedDate != null) {
                            selectedDate = pickedDate;
                            dateController.text = dateFormat.format(selectedDate);
                          }
                        },
                        style: AppTextStyles.bodyMediumOf(context),
                      ),
                      const Gap(16),
                      TextField(
                        controller: notesController,
                        decoration: InputDecoration(
                          labelText: 'Notes (Optional)',
                          hintText: 'Add any additional notes',
                          prefixIcon: const Icon(Icons.note_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
                          ),
                        ),
                        maxLines: 3,
                        style: AppTextStyles.bodyMediumOf(context),
                      ),
                    ],
                  ),
                ),
              ),
              const Gap(24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            const Gap(8),
            FilledButton(
              onPressed: () async {
                final amountText = amountController.text.trim();
                if (amountText.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter an amount'),
                    ),
                  );
                  return;
                }

                final amount = double.tryParse(amountText);
                if (amount == null || amount <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter a valid amount'),
                    ),
                  );
                  return;
                }

                // Save advance
                try {
                  final advance = Advance(
                    tripId: _trip.id!,
                    amount: amount,
                    date: selectedDate,
                    notes: notesController.text.trim().isEmpty 
                        ? null 
                        : notesController.text.trim(),
                    createdAt: DateTime.now(),
                  );

                  await ref.read(advancesProvider(_trip.id!).notifier).addAdvance(advance);
                  
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Advance of ₹${amount.toStringAsFixed(2)} recorded for ${dateFormat.format(selectedDate)}',
                        ),
                      ),
                    );
                  }
                } catch (e) {
                  if (ctx.mounted) {
                    ErrorHandler.showError(ctx, e);
                  }
                }
              },
              child: const Text('Add Advance'),
            ),
          ],
        ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAdvanceDialog(BuildContext context, Advance advance) {
    final amountController = TextEditingController(text: advance.amount.toStringAsFixed(0));
    final dateController = TextEditingController();
    final notesController = TextEditingController(text: advance.notes ?? '');
    DateTime selectedDate = advance.date;
    final dateFormat = DateFormat('MMM dd, yyyy');

    dateController.text = dateFormat.format(selectedDate);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        // Keep the form and its buttons above the keyboard.
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Advance details',
                style: AppTextStyles.headline2Of(context),
              ),
              const Gap(24),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: amountController,
                        decoration: InputDecoration(
                          labelText: 'Amount (₹)',
                          hintText: 'Enter advance amount',
                          prefixIcon: const Icon(Icons.currency_rupee),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
                          ),
                        ),
                        keyboardType: TextInputType.number,
                        style: AppTextStyles.bodyMediumOf(context),
                        enabled: _trip.status == 'Active',
                      ),
                      const Gap(16),
                      TextField(
                        controller: dateController,
                        decoration: InputDecoration(
                          labelText: 'Date',
                          prefixIcon: const Icon(Icons.calendar_today),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
                          ),
                        ),
                        readOnly: true,
                        onTap: _trip.status == 'Active' ? () async {
                          final pickedDate = await showDatePicker(
                            context: ctx,
                            initialDate: selectedDate,
                            firstDate: _trip.startDate.subtract(const Duration(days: 365)),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (pickedDate != null) {
                            selectedDate = pickedDate;
                            dateController.text = dateFormat.format(selectedDate);
                          }
                        } : null,
                        style: AppTextStyles.bodyMediumOf(context),
                      ),
                      const Gap(16),
                      TextField(
                        controller: notesController,
                        decoration: InputDecoration(
                          labelText: 'Notes (Optional)',
                          hintText: 'Add any additional notes',
                          prefixIcon: const Icon(Icons.note_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
                          ),
                        ),
                        maxLines: 3,
                        style: AppTextStyles.bodyMediumOf(context),
                        enabled: _trip.status == 'Active',
                      ),
                    ],
                  ),
                ),
              ),
              const Gap(24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (_trip.status == 'Active')
                    TextButton(
                      onPressed: () async {
                        final confirmed = await showDialog<bool>(
                          context: ctx,
                          builder: (context) => AlertDialog(
                            title: const Text('Delete advance?'),
                            content: const Text(
                              'Are you sure you want to delete this advance entry?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('Cancel'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(context, true),
                                style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
                                child: const Text('Delete'),
                              ),
                            ],
                          ),
                        );

                        if (confirmed == true && ctx.mounted) {
                          try {
                            await ref.read(advancesProvider(_trip.id!).notifier).deleteAdvance(advance.id!);
                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Advance deleted successfully')),
                              );
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              ErrorHandler.showError(ctx, e);
                            }
                          }
                        }
                      },
                      style: TextButton.styleFrom(foregroundColor: Colors.red),
                      child: const Text('Delete'),
                    )
                  else
                    const SizedBox.shrink(),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Close'),
                      ),
                      if (_trip.status == 'Active') ...[
                        const Gap(8),
                        FilledButton(
                          onPressed: () async {
                            final amountText = amountController.text.trim();
                            if (amountText.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Please enter an amount'),
                                ),
                              );
                              return;
                            }

                            final amount = double.tryParse(amountText);
                            if (amount == null || amount <= 0) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Please enter a valid amount'),
                                ),
                              );
                              return;
                            }

                            // Update advance
                            try {
                              final updatedAdvance = advance.copyWith(
                                amount: amount,
                                date: selectedDate,
                                notes: notesController.text.trim().isEmpty 
                                    ? null 
                                    : notesController.text.trim(),
                              );

                              await ref.read(advancesProvider(_trip.id!).notifier).updateAdvance(updatedAdvance);
                              
                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Advance updated successfully'),
                                  ),
                                );
                              }
                            } catch (e) {
                              if (ctx.mounted) {
                                ErrorHandler.showError(ctx, e);
                              }
                            }
                          },
                          child: const Text('Save'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _navigateToAddExpense(BuildContext context) async {
    final aiDisabledReason = await aiScanDisabledReason(ref);
    if (!context.mounted) return;
    final action = await showAddExpenseSheet(
      context,
      tripName: _trip.name,
      aiDisabledReason: aiDisabledReason,
    );
    if (action == null || !context.mounted) return;
    if (action == ShareAction.aiScan) {
      _processAiScan(context);
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ExpenseFormScreen(tripId: _trip.id!),
        ),
      );
    }
  }

  Future<void> _processAiScan(BuildContext context) async {
    final activeKeyAsync = ref.read(activeGeminiKeyProvider);
    final apiKey = activeKeyAsync.value?.apiKey;

    if (apiKey == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Please configure an active Gemini API key in Profile settings first.',
            ),
          ),
        );
      }
      return;
    }

    // Show selection dialog for AI Scan source
    final parentContext = context;
    final List<String>? selectedPaths =
        await showModalBottomSheet<List<String>>(
          context: context,
          builder: (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'AI-Scan source',
                  style: AppTextStyles.headline2Of(context).copyWith(
                    fontSize: 18,
                  ),
                ),
                const Gap(16),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppDesign.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppDesign.smallBorderRadius + 2),
                    ),
                    child: Icon(
                      Icons.document_scanner_outlined,
                      color: AppDesign.primary,
                    ),
                  ),
                  title: Text(
                    'Smart Scan (Camera or Gallery)',
                    style: AppTextStyles.bodyMediumOf(context),
                  ),
                  onTap: () async {
                    final cameraGranted = await PermissionUtils.requestCamera(parentContext);
                    if (!cameraGranted || !parentContext.mounted) return;
                    final galleryGranted = await PermissionUtils.requestGallery(parentContext);
                    if (!galleryGranted || !parentContext.mounted) return;
                    final paths = await ImageUtils.scanDocument(parentContext);
                    if (ctx.mounted) Navigator.pop(ctx, paths);
                  },
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppDesign.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppDesign.smallBorderRadius + 2),
                    ),
                    child: Icon(
                      Icons.picture_as_pdf_outlined,
                      color: AppDesign.primary,
                    ),
                  ),
                  title: Text(
                    'Upload PDF Document',
                    style: AppTextStyles.bodyMediumOf(context),
                  ),
                  onTap: () async {
                    final granted = await PermissionUtils.requestStorageForFiles(parentContext);
                    if (!granted || !parentContext.mounted) return;
                    final pdfPath = await ImageUtils.pickPdfFile();
                    if (pdfPath == null || !parentContext.mounted) return;
                    // Each page becomes an image; large PDFs ask first (page limit).
                    final paths = await PdfImport.toImages(parentContext, [pdfPath]);
                    if (ctx.mounted) Navigator.pop(ctx, paths ?? const <String>[]);
                  },
                ),
                const Gap(20),
              ],
            ),
          ),
        );

    if (selectedPaths == null || selectedPaths.isEmpty) return;

    if (!context.mounted) return;
    showProgressDialog(context, 'Reading the bill with AI…');

    final modelAsync = ref.read(geminiModelProvider);
    final selectedModel = modelAsync.value;

    final geminiService = GeminiService();
    // All pages are sent (the service caps at 6) so multi-page tickets and
    // folios are read the same way every time.
    final result = await geminiService.analyzeBill(
      apiKey: apiKey,
      imagePaths: selectedPaths,
      availableHeads: ExpenseConstants.heads,
      availableSubHeads: ExpenseConstants.subHeads,
      tripLocations: _trip.cities,
      modelName: selectedModel,
    );

    if (!context.mounted) return;
    Navigator.pop(context); // Close loading dialog

    // The form applies the cleaned-up result and builds the remark itself,
    // exactly as it does for files shared into the app.
    final initialData = <String, dynamic>{
      'billPaths': selectedPaths,
      if (result != null)
        'aiResult': GeminiService.normalizeResult(
          result,
          tripCities: _trip.cities,
        ),
    };

    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            ExpenseFormScreen(tripId: _trip.id!, initialData: initialData),
      ),
    );
  }

  Future<void> _navigateToExpenseDetail(BuildContext context, Expense expense) async {
    final shouldEdit = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => ExpenseDetailViewScreen(
          expense: expense,
          trip: _trip,
        ),
      ),
    );
    if (shouldEdit == true && _trip.status == 'Active' && context.mounted) {
      _navigateToEditExpense(context, expense);
    }
  }

  void _navigateToEditExpense(BuildContext context, Expense expense) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            ExpenseFormScreen(tripId: _trip.id!, expense: expense),
      ),
    );
  }
}

/// One figure in the trip summary card (same style as the home summary).
class _SummaryStat extends StatelessWidget {
  final String label;
  final String value;
  final String detail;
  final Color? color;
  final Widget? action;

  const _SummaryStat({
    required this.label,
    required this.value,
    required this.detail,
    this.color,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTextStyles.captionOf(context), maxLines: 1, overflow: TextOverflow.ellipsis),
          const Gap(4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppTextStyles.headline2Of(context).copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
          action ?? Text(detail, style: AppTextStyles.captionOf(context), maxLines: 2),
        ],
      ),
    );
  }
}
