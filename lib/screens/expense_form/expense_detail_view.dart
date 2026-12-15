import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';


import '../../core/constants/expense_icons.dart';
import '../../core/services/error_handler.dart';
import '../../core/services/shared_storage.dart';
import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../../models/expense.dart';
import '../../models/trip.dart';
import '../../providers/trip_provider.dart';
import '../dashboard/trip_card.dart' show formatInr, tripStatusColor, tripStatusLabel, TripStatusPill;
import '../profile/settings_widgets.dart';
import '../../widgets/expense_icon.dart';

bool _isPdf(String path) => path.toLowerCase().endsWith('.pdf');

bool _isMissing(String path) =>
    !kIsWeb && path.isNotEmpty && !path.startsWith('http') && !File(path).existsSync();

ImageProvider _imageOf(String path) =>
    kIsWeb ? NetworkImage(path) as ImageProvider : FileImage(File(path));

/// "Tue, 3 Dec 2026"; "1–3 Dec 2026 · 2 nights" for stays;
/// "1–3 Dec 2026 · 3 days" for other multi-day expenses.
String formatExpenseDates(Expense e) {
  final s = DateUtils.dateOnly(e.startDate);
  final end = DateUtils.dateOnly(e.endDate);
  if (s == end) return DateFormat('EEE, d MMM yyyy').format(s);
  final String range;
  if (s.year == end.year && s.month == end.month) {
    range = '${s.day}–${DateFormat('d MMM yyyy').format(end)}';
  } else if (s.year == end.year) {
    range = '${DateFormat('d MMM').format(s)} – ${DateFormat('d MMM yyyy').format(end)}';
  } else {
    range = '${DateFormat('d MMM yyyy').format(s)} – ${DateFormat('d MMM yyyy').format(end)}';
  }
  final days = end.difference(s).inDays;
  if (e.head == 'Accommodation') {
    return '$range · ${days == 1 ? '1 night' : '$days nights'}';
  }
  return '$range · ${days + 1} days';
}

/// Read-only view of one expense, in the style of the trip screen.
/// Pops `true` when the user wants to edit (the trip screen opens the form).
class ExpenseDetailViewScreen extends ConsumerStatefulWidget {
  final Expense expense;
  final Trip trip;

  const ExpenseDetailViewScreen({
    super.key,
    required this.expense,
    required this.trip,
  });

  @override
  ConsumerState<ExpenseDetailViewScreen> createState() => _ExpenseDetailViewScreenState();
}

class _ExpenseDetailViewScreenState extends ConsumerState<ExpenseDetailViewScreen> {
  bool get _canEdit => widget.trip.status == 'Active';

  void _edit() => Navigator.pop(context, true);

  @override
  Widget build(BuildContext context) {
    final e = widget.expense;
    return Scaffold(
      backgroundColor: AppDesign.surfaceOf(context),
      appBar: AppBar(
        title: const Text('Expense', style: TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: AppDesign.surfaceOf(context),
        surfaceTintColor: Colors.transparent,
        actions: [
          if (_canEdit)
            PopupMenuButton<String>(
              tooltip: 'More options',
              icon: const Icon(Icons.more_vert),
              onSelected: (_) => _deleteExpense(),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'DELETE',
                  child: ListTile(
                    leading: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
                    title: Text(
                      'Delete expense',
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppDesign.screenHorizontalPadding,
          8,
          AppDesign.screenHorizontalPadding,
          32,
        ),
        children: [
          _header(context, e),
          const Gap(24),
          SettingsSection(title: 'Details', children: _detailRows(e)),
          _remark(context, e),
          _bills(context, e),
          _footer(context, e),
        ],
      ),
      bottomNavigationBar: _canEdit
          ? Container(
              decoration: BoxDecoration(
                color: AppDesign.surfaceElevatedOf(context),
                border: Border(top: BorderSide(color: AppDesign.borderOf(context))),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: FilledButton.icon(
                    onPressed: _edit,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit expense', style: TextStyle(fontSize: 16)),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  ),
                ),
              ),
            )
          : null,
    );
  }

  Widget _header(BuildContext context, Expense e) {
    final color = getExpenseHeadColor(e.head);
    final sub = e.subHead?.trim() ?? '';
    return OutlinedCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Center(child: ExpenseIcon(head: e.head, subHead: e.subHead, color: color, size: 24)),
              ),
              const Gap(16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sub.isNotEmpty ? sub : e.head,
                      style: AppTextStyles.bodyLargeOf(context).copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (sub.isNotEmpty)
                      Text(
                        e.head,
                        style: AppTextStyles.bodyMediumOf(context).copyWith(
                          color: AppDesign.textSecondaryOf(context),
                        ),
                      ),
                  ],
                ),
              ),
              if (!_canEdit) TripStatusPill(status: widget.trip.status),
            ],
          ),
          const Gap(16),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatInr(e.amount),
              style: AppTextStyles.headline1Of(context).copyWith(
                fontSize: 32,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (!_canEdit) ...[
            const Gap(8),
            Text(
              'This trip is ${tripStatusLabel(widget.trip.status).toLowerCase()}. '
              'Reopen the trip to change this expense.',
              style: AppTextStyles.bodyMediumOf(context).copyWith(
                color: AppDesign.textSecondaryOf(context),
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _detailRows(Expense e) {
    final to = e.toCity?.trim() ?? '';
    final city = e.city.trim();
    final route = city.isNotEmpty && to.isNotEmpty && to != city;
    return [
      SettingsTile(
        icon: Icons.calendar_today_outlined,
        title: e.head == 'Accommodation' ? 'Stay' : 'Date',
        subtitle: formatExpenseDates(e),
      ),
      if (route)
        SettingsTile(icon: Icons.route_outlined, title: 'Route', subtitle: '$city → $to')
      else if (city.isNotEmpty)
        SettingsTile(icon: Icons.place_outlined, title: 'City', subtitle: city),
      if (e.pax != null)
        SettingsTile(
          icon: Icons.group_outlined,
          title: 'People',
          subtitle: e.pax == 1 ? '1 person' : '${e.pax} people',
        ),
    ];
  }

  /// The notes are printed as the expense's remark in Excel and PDF reports.
  Widget _remark(BuildContext context, Expense e) {
    final text = e.notes?.trim() ?? '';
    return SettingsSection(
      title: 'Report remark',
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                text.isEmpty ? 'No remark' : text,
                style: AppTextStyles.bodyLargeOf(context).copyWith(
                  fontSize: 16,
                  height: 1.4,
                  color: text.isEmpty ? AppDesign.textTertiaryOf(context) : null,
                ),
              ),
              const Gap(6),
              Text(
                'Printed next to this expense in the Excel and PDF reports.',
                style: AppTextStyles.captionOf(context),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _bills(BuildContext context, Expense e) {
    final paths = e.billPaths;
    final warn = tripStatusColor(context, 'In-process');
    if (paths.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Material(
          color: warn.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.receipt_long_outlined, color: warn),
                const Gap(16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'No bill attached',
                        style: AppTextStyles.bodyLargeOf(context).copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                          color: warn,
                        ),
                      ),
                      const Gap(2),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          'Your company may need a bill to reimburse this expense.',
                          style: AppTextStyles.bodyMediumOf(context).copyWith(
                            color: AppDesign.textSecondaryOf(context),
                          ),
                        ),
                      ),
                      if (_canEdit)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: _edit,
                            icon: const Icon(Icons.add),
                            label: const Text('Add bill'),
                          ),
                        )
                      else
                        const Gap(8),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final missing = paths.where(_isMissing).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 16, bottom: 8),
            child: Semantics(
              header: true,
              child: Text(
                paths.length == 1 ? 'Bill' : 'Bills · ${paths.length}',
                style: AppTextStyles.bodyMediumOf(context).copyWith(
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ),
          SizedBox(
            height: 160,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: paths.length,
              separatorBuilder: (_, _) => const Gap(12),
              itemBuilder: (context, i) => _BillThumb(
                path: paths[i],
                label: paths.length == 1 ? null : '${i + 1}',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    fullscreenDialog: true,
                    builder: (_) => BillViewer(paths: paths, initialIndex: i),
                  ),
                ),
              ),
            ),
          ),
          if (missing > 0) ...[
            const Gap(8),
            Text(
              missing == 1
                  ? '1 file not found on this phone.${_canEdit ? ' Re-attach it in Edit.' : ''}'
                  : '$missing files not found on this phone.${_canEdit ? ' Re-attach them in Edit.' : ''}',
              style: AppTextStyles.bodyMediumOf(context).copyWith(
                color: warn,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _footer(BuildContext context, Expense e) {
    final added = DateFormat('d MMM yyyy, h:mm a').format(e.createdAt);
    final by = e.createdBy?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.only(left: 16),
      child: Text(
        by.isEmpty ? 'Added $added' : 'Added $added by $by',
        style: AppTextStyles.captionOf(context),
      ),
    );
  }

  Future<void> _deleteExpense() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete expense?'),
        content: Text(
          '${widget.expense.subHead ?? widget.expense.head} of '
          '${formatInr(widget.expense.amount)} will be removed from this trip. '
          "This can't be undone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(expensesProvider(widget.trip.id!).notifier).deleteExpense(widget.expense.id!);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(const SnackBar(content: Text('Expense deleted')));
    } catch (err) {
      if (mounted) ErrorHandler.showError(context, err);
    }
  }
}

/// Bill tile: image thumbnail, PDF tile, or "File not found".
class _BillThumb extends StatelessWidget {
  final String path;
  final String? label;
  final VoidCallback onTap;

  const _BillThumb({required this.path, required this.onTap, this.label});

  @override
  Widget build(BuildContext context) {
    final missing = _isMissing(path);
    final warn = tripStatusColor(context, 'In-process');
    final secondary = AppDesign.textSecondaryOf(context);

    Widget placeholder(IconData icon, String text, Color color) => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 32, color: color),
            const Gap(6),
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppTextStyles.captionOf(context).copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ],
        );

    final Widget content;
    if (missing) {
      content = placeholder(Icons.error_outline, 'File not\nfound', warn);
    } else if (_isPdf(path)) {
      content = placeholder(Icons.picture_as_pdf_outlined, 'PDF', secondary);
    } else {
      content = Image(
        image: ResizeImage(_imageOf(path), width: 360),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder(Icons.broken_image_outlined, "Can't show", secondary),
      );
    }

    return Semantics(
      button: true,
      label: label == null ? 'Open bill' : 'Open bill $label',
      child: Material(
        color: AppDesign.surfaceElevatedOf(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: missing ? warn : AppDesign.borderOf(context)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 120,
            height: 160,
            child: Stack(
              fit: StackFit.expand,
              children: [
                content,
                if (label != null)
                  Positioned(
                    left: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        label!,
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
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

/// Full-screen viewer for all bills of an expense: swipe between them,
/// pinch to zoom images, open PDFs in another app.
class BillViewer extends StatefulWidget {
  final List<String> paths;
  final int initialIndex;

  const BillViewer({super.key, required this.paths, this.initialIndex = 0});

  @override
  State<BillViewer> createState() => _BillViewerState();
}

class _BillViewerState extends State<BillViewer> {
  late final PageController _controller = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.paths.length;
    return Theme(
      data: ThemeData.dark(useMaterial3: true).copyWith(
        textTheme: ThemeData.dark().textTheme.apply(fontFamily: AppTextStyles.fontFamily),
      ),
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          leading: IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(total == 1 ? 'Bill' : 'Bill ${_index + 1} of $total'),
        ),
        body: PageView.builder(
          controller: _controller,
          itemCount: total,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (context, i) => _page(context, widget.paths[i]),
        ),
      ),
    );
  }

  Widget _page(BuildContext context, String path) {
    Widget message(IconData icon, String title, String body, {Widget? action}) => Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 56, color: Colors.white70),
                const Gap(16),
                Text(title, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
                const Gap(8),
                Text(body, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
                if (action != null) ...[const Gap(24), action],
              ],
            ),
          ),
        );

    if (_isMissing(path)) {
      return message(
        Icons.error_outline,
        'File not found',
        'This bill is no longer on this phone. Re-attach it by editing the expense.',
      );
    }
    if (_isPdf(path)) {
      return message(
        Icons.picture_as_pdf_outlined,
        'PDF bill',
        path.split(RegExp(r'[/\\]')).last,
        action: FilledButton.icon(
          onPressed: () => SharedStorage.open(path, mimeType: 'application/pdf'),
          icon: const Icon(Icons.open_in_new),
          label: const Text('Open in PDF viewer'),
        ),
      );
    }
    return InteractiveViewer(
      minScale: 1,
      maxScale: 5,
      child: Center(
        child: Image(
          image: _imageOf(path),
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => message(
            Icons.broken_image_outlined,
            "Can't show this bill",
            'The file may be damaged.',
          ),
        ),
      ),
    );
  }
}
