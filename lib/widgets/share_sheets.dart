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

/// Lists the trip's expenses, newest first, to attach shared files to.
Future<Expense?> showExistingExpensePicker(
  BuildContext context, {
  required Trip trip,
  required List<Expense> expenses,
}) {
  final sorted = List<Expense>.from(expenses)
    ..sort((a, b) => b.startDate.compareTo(a.startDate));
  final dateFormat = DateFormat('dd MMM yyyy');
  return _showSheet<Expense>(
    context,
    title: 'Add to which expense?',
    subtitle: trip.name,
    scrollable: true,
    children: sorted.isEmpty
        ? [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Text(
                'This trip has no expenses yet. Share again and choose '
                'Manual Entry or AI-Scan Receipt.',
                style: AppTextStyles.bodyMediumOf(context),
              ),
            ),
          ]
        : [
            for (final e in sorted)
              Builder(
                builder: (ctx) {
                  final attachments = e.billPaths.length;
                  final details = [
                    dateFormat.format(e.startDate),
                    '₹${e.amount.toStringAsFixed(2)}',
                    if (attachments > 0)
                      attachments == 1 ? '1 attachment' : '$attachments attachments',
                  ].join(' · ');
                  final notes = e.notes?.trim() ?? '';
                  return ListTile(
                    leading: Icon(getExpenseIcon(e.head, e.subHead)),
                    title: Text(
                      notes.isNotEmpty ? notes : (e.subHead ?? e.head),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text('${e.head}${e.subHead != null ? ' › ${e.subHead}' : ''}\n$details'),
                    isThreeLine: true,
                    onTap: () => Navigator.pop(ctx, e),
                  );
                },
              ),
          ],
  );
}
