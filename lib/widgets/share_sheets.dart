import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';

import '../core/constants/expense_icons.dart';
import '../core/theme/app_design.dart';
import '../core/theme/app_text_styles.dart';
import '../models/expense.dart';
import '../models/trip.dart';
import '../providers/connectivity_provider.dart';
import '../providers/gemini_provider.dart';

/// What to do with files shared into the app.
enum ShareAction { aiScan, addToExisting, manual }

Future<T?> _showSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required List<Widget> children,
  bool scrollable = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: scrollable,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      final header = Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppTextStyles.headline2Of(ctx).copyWith(fontSize: 18)),
            if (subtitle != null) ...[
              const Gap(2),
              Text(subtitle, style: AppTextStyles.captionOf(ctx)),
            ],
          ],
        ),
      );
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.75,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 12),
                  children: children,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Bottom sheet to pick which active trip shared files go to.
Future<Trip?> showShareTripPicker(BuildContext context, List<Trip> trips) {
  final dateFormat = DateFormat('dd MMM yyyy');
  return _showSheet<Trip>(
    context,
    title: 'Choose a trip',
    scrollable: true,
    children: [
      for (final trip in trips)
        Builder(
          builder: (ctx) => ListTile(
            leading: const Icon(Icons.luggage_outlined),
            title: Text(trip.name),
            subtitle: Text(
              trip.cities.isEmpty
                  ? dateFormat.format(trip.startDate)
                  : '${dateFormat.format(trip.startDate)} · ${trip.cities.join(', ')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => Navigator.pop(ctx, trip),
          ),
        ),
    ],
  );
}

/// Why AI-Scan can't be used right now (no active Gemini key, offline), or
/// null if it can.
Future<String?> aiScanDisabledReason(WidgetRef ref) async {
  try {
    final keys = await ref.read(geminiKeysProvider.future);
    if (keys.firstWhereOrNull((k) => k.isActive) == null) {
      return 'Add a Gemini API key in Profile to use AI-Scan';
    }
  } catch (_) {
    return 'Gemini key could not be loaded';
  }
  if (!ref.read(isOnlineProvider)) return "You're offline";
  return null;
}

/// The three choices for shared files: AI-Scan, add to an existing expense,
/// or manual entry. [aiDisabledReason] greys out AI-Scan and says why.
Future<ShareAction?> showShareActionsSheet(
  BuildContext context, {
  required String tripName,
  required int fileCount,
  String? aiDisabledReason,
}) {
  return _showActionsSheet(
    context,
    title: 'Add to $tripName',
    subtitle: fileCount == 1 ? '1 file shared' : '$fileCount files shared',
    aiDisabledReason: aiDisabledReason,
    includeAddToExisting: true,
  );
}

/// The two choices for the trip's Add Expense button: AI-Scan or manual entry.
Future<ShareAction?> showAddExpenseSheet(
  BuildContext context, {
  required String tripName,
  String? aiDisabledReason,
}) {
  return _showActionsSheet(
    context,
    title: 'Add Expense',
    subtitle: tripName,
    aiDisabledReason: aiDisabledReason,
    includeAddToExisting: false,
  );
}

Future<ShareAction?> _showActionsSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  String? aiDisabledReason,
  required bool includeAddToExisting,
}) {
  return _showSheet<ShareAction>(
    context,
    title: title,
    subtitle: subtitle,
    children: [
      _ShareActionTile(
        icon: Icons.auto_awesome_outlined,
        title: 'AI-Scan Receipt',
        subtitle: aiDisabledReason ?? 'Fill in the expense automatically with Gemini AI',
        action: ShareAction.aiScan,
        enabled: aiDisabledReason == null,
      ),
      if (includeAddToExisting)
        const _ShareActionTile(
          icon: Icons.post_add_outlined,
          title: 'Add to Existing Expense',
          subtitle: 'Attach to an expense already in this trip',
          action: ShareAction.addToExisting,
        ),
      const _ShareActionTile(
        icon: Icons.edit_note_outlined,
        title: 'Manual Entry',
        subtitle: 'Fill in the expense yourself',
        action: ShareAction.manual,
      ),
    ],
  );
}

class _ShareActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final ShareAction action;
  final bool enabled;

  const _ShareActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.action,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final color = enabled ? primary : AppDesign.textTertiaryOf(context);
    return ListTile(
      enabled: enabled,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppDesign.smallBorderRadius + 2),
        ),
        child: Icon(icon, color: color),
      ),
      title: Text(
        title,
        style: AppTextStyles.bodyLargeOf(context).copyWith(
          fontWeight: FontWeight.w600,
          color: enabled ? null : AppDesign.textTertiaryOf(context),
        ),
      ),
      subtitle: Text(subtitle, style: AppTextStyles.captionOf(context)),
      trailing: enabled ? const Icon(Icons.chevron_right_rounded) : null,
      onTap: enabled ? () => Navigator.pop(context, action) : null,
    );
  }
}

/// Lists the trip's expenses to attach shared files to: grouped by date,
/// newest first, with a collapsible Filters pane (category, sub-category,
/// "without a bill first"). Opens at 3/4 height and can be dragged taller.
Future<Expense?> showExistingExpensePicker(
  BuildContext context, {
  required Trip trip,
  required List<Expense> expenses,
}) {
  return showModalBottomSheet<Expense>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (ctx, scrollController) => ExistingExpensePicker(
        trip: trip,
        expenses: expenses,
        scrollController: scrollController,
        onSelected: (e) => Navigator.pop(ctx, e),
      ),
    ),
  );
}

class ExistingExpensePicker extends StatefulWidget {
  final Trip trip;
  final List<Expense> expenses;
  final ScrollController? scrollController;
  final ValueChanged<Expense> onSelected;

  const ExistingExpensePicker({
    super.key,
    required this.trip,
    required this.expenses,
    this.scrollController,
    required this.onSelected,
  });

  @override
  State<ExistingExpensePicker> createState() => _ExistingExpensePickerState();
}

class _ExistingExpensePickerState extends State<ExistingExpensePicker> {
  static final NumberFormat _inr =
      NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

  bool _filtersOpen = false;
  String? _head;
  String? _subHead;
  bool _withoutBillFirst = false;

  int get _activeFilterCount =>
      (_head != null ? 1 : 0) + (_subHead != null ? 1 : 0) + (_withoutBillFirst ? 1 : 0);

  List<Expense> get _filtered => widget.expenses
      .where((e) => _head == null || e.head == _head)
      .where((e) => _subHead == null || e.subHead == _subHead)
      .toList()
    ..sort((a, b) {
      final byDate = b.startDate.compareTo(a.startDate);
      return byDate != 0 ? byDate : (b.id ?? 0).compareTo(a.id ?? 0);
    });

  /// Count of expenses per value, in first-seen order of [values].
  Map<String, int> _counts(Iterable<String> values) {
    final counts = <String, int>{};
    for (final v in values) {
      counts[v] = (counts[v] ?? 0) + 1;
    }
    return counts;
  }

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    if (day == today) return 'Today';
    if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return DateFormat('EEE, d MMM yyyy').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;
    final rows = <Widget>[];

    void addGroup(String label, List<Expense> group) {
      if (group.isEmpty) return;
      rows.add(_GroupHeader(label));
      rows.addAll(group.map((e) => _ExpenseRow(
            expense: e,
            amount: _inr.format(e.amount),
            onTap: () => widget.onSelected(e),
          )));
    }

    var dated = items;
    if (_withoutBillFirst) {
      addGroup('Without a bill', items.where((e) => e.billPaths.isEmpty).toList());
      dated = items.where((e) => e.billPaths.isNotEmpty).toList();
    }
    String? currentDay;
    var group = <Expense>[];
    for (final e in dated) {
      final label = _dayLabel(e.startDate);
      if (label != currentDay) {
        if (currentDay != null) addGroup(currentDay, group);
        currentDay = label;
        group = [];
      }
      group.add(e);
    }
    if (currentDay != null) addGroup(currentDay, group);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Add to which expense?',
                      style: AppTextStyles.headline2Of(context).copyWith(fontSize: 18),
                    ),
                    Text(widget.trip.name, style: AppTextStyles.captionOf(context)),
                  ],
                ),
              ),
              if (widget.expenses.isNotEmpty)
                TextButton.icon(
                  onPressed: () => setState(() => _filtersOpen = !_filtersOpen),
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: Text(_activeFilterCount == 0
                      ? 'Filters'
                      : 'Filters ($_activeFilterCount)'),
                ),
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: _filtersOpen ? _buildFilters(context) : const SizedBox(width: double.infinity),
        ),
        const Divider(height: 1),
        Expanded(
          child: widget.expenses.isEmpty
              ? _message(
                  context,
                  'This trip has no expenses yet. Share again and choose '
                  'Manual Entry or AI-Scan Receipt.',
                )
              : items.isEmpty
                  ? _message(context, 'No expenses match these filters.')
                  : ListView(
                      controller: widget.scrollController,
                      padding: const EdgeInsets.only(bottom: 16),
                      children: rows,
                    ),
        ),
      ],
    );
  }

  Widget _message(BuildContext context, String text) {
    return ListView(
      controller: widget.scrollController,
      padding: const EdgeInsets.all(20),
      children: [Text(text, style: AppTextStyles.bodyMediumOf(context))],
    );
  }

  Widget _buildFilters(BuildContext context) {
    final headCounts = _counts(widget.expenses.map((e) => e.head));
    final subCounts = _head == null
        ? const <String, int>{}
        : _counts(widget.expenses
            .where((e) => e.head == _head && e.subHead != null)
            .map((e) => e.subHead!));

    Widget chip(String label, int count, bool selected, VoidCallback onTap, {IconData? icon}) {
      return FilterChip(
        avatar: icon != null ? Icon(icon, size: 16) : null,
        label: Text('$label ($count)'),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => onTap(),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Category', style: AppTextStyles.captionOf(context)),
          const Gap(6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in headCounts.entries)
                chip(
                  entry.key,
                  entry.value,
                  _head == entry.key,
                  () => setState(() {
                    _head = _head == entry.key ? null : entry.key;
                    _subHead = null;
                  }),
                  icon: getExpenseIcon(entry.key, null),
                ),
            ],
          ),
          if (subCounts.isNotEmpty) ...[
            const Gap(10),
            Text('Sub-category', style: AppTextStyles.captionOf(context)),
            const Gap(6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in subCounts.entries)
                  chip(
                    entry.key,
                    entry.value,
                    _subHead == entry.key,
                    () => setState(
                      () => _subHead = _subHead == entry.key ? null : entry.key,
                    ),
                    icon: getExpenseIcon(_head!, entry.key),
                  ),
              ],
            ),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Show expenses without a bill first'),
            value: _withoutBillFirst,
            onChanged: (v) => setState(() => _withoutBillFirst = v),
          ),
          if (_activeFilterCount > 0)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => setState(() {
                  _head = null;
                  _subHead = null;
                  _withoutBillFirst = false;
                }),
                child: const Text('Clear filters'),
              ),
            ),
        ],
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  final String label;
  const _GroupHeader(this.label);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Text(
        label.toUpperCase(),
        style: AppTextStyles.captionOf(context).copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: 1.0,
        ),
      ),
    );
  }
}

/// Category icon in its colour, short title, bold amount, one detail line,
/// and whether the expense already has bills.
class _ExpenseRow extends StatelessWidget {
  final Expense expense;
  final String amount;
  final VoidCallback onTap;

  const _ExpenseRow({required this.expense, required this.amount, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final e = expense;
    final color = getExpenseHeadColor(e.head);
    final bills = e.billPaths.length;
    final remark = e.notes?.trim() ?? '';
    final detail = [
      if (e.city.trim().isNotEmpty)
        (e.toCity != null && e.toCity!.isNotEmpty && e.toCity != e.city)
            ? '${e.city} → ${e.toCity}'
            : e.city,
      if (remark.isNotEmpty) remark,
    ].join(' · ');

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(getExpenseIcon(e.head, e.subHead), color: color, size: 20),
            ),
            const Gap(12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.subHead ?? e.head,
                    style: AppTextStyles.bodyLargeOf(context).copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      style: AppTextStyles.captionOf(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            const Gap(12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  amount,
                  style: AppTextStyles.bodyLargeOf(context).copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Gap(2),
                bills == 0
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: Colors.orange.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'No bill',
                          style: AppTextStyles.captionOf(context).copyWith(
                            color: Colors.orange.shade800,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.attach_file_rounded,
                              size: 14, color: AppDesign.textTertiaryOf(context)),
                          Text('$bills', style: AppTextStyles.captionOf(context)),
                        ],
                      ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
