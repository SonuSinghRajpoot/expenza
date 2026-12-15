import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../core/services/error_handler.dart';
import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../../models/trip.dart';
import '../../providers/trip_provider.dart';
import '../../widgets/shimmer_loading.dart';
import '../search/search_screen.dart';
import 'trip_card.dart';
import 'widgets/trip_form_sheet.dart';

/// Home screen: money-first summary, status tabs, and the trips list.
class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  static const _statuses = ['Active', 'In-process', 'Settled'];

  final ScrollController _scroll = ScrollController();
  String _status = 'Active';
  bool _fabExtended = true;

  @override
  void initState() {
    super.initState();
    // New trip shrinks to a round + while scrolling, so it covers less.
    _scroll.addListener(() {
      final extended = _scroll.offset < 24;
      if (extended != _fabExtended) setState(() => _fabExtended = extended);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  static String _statusOf(Trip t) => _statuses.contains(t.status) ? t.status : 'Active';

  @override
  Widget build(BuildContext context) {
    final tripsAsync = ref.watch(tripListProvider);

    return Scaffold(
      backgroundColor: AppDesign.surfaceOf(context),
      body: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverAppBar.large(
            // Semi-bold: the default regular weight looks thin this large.
            title: const Text(
              'Trips',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            backgroundColor: AppDesign.surfaceOf(context),
            surfaceTintColor: Colors.transparent,
            actions: [
              IconButton(
                tooltip: 'Search',
                icon: const Icon(Icons.search),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SearchScreen()),
                ),
              ),
            ],
          ),
          ...tripsAsync.when(
            data: (trips) => trips.isEmpty ? [_emptyState(context)] : _content(context, trips),
            loading: () => [
              const SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: AppDesign.screenHorizontalPadding),
                sliver: SliverList(
                  delegate: SliverChildListDelegate.fixed([
                    TripCardSkeleton(),
                    TripCardSkeleton(),
                    TripCardSkeleton(),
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
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showTripFormSheet(context),
        isExtended: _fabExtended,
        icon: const Icon(Icons.add),
        label: const Text('New trip'),
        tooltip: 'New trip',
      ),
    );
  }

  List<Widget> _content(BuildContext context, List<Trip> trips) {
    final byStatus = {
      for (final s in _statuses) s: trips.where((t) => _statusOf(t) == s).toList(),
    };
    final shown = byStatus[_status]!;

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(
          AppDesign.screenHorizontalPadding,
          0,
          AppDesign.screenHorizontalPadding,
          16,
        ),
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _MoneySummary(
                activeTrips: byStatus['Active']!,
                submittedTrips: byStatus['In-process']!,
              ),
              const Gap(16),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  for (final s in _statuses)
                    ButtonSegment(
                      value: s,
                      label: Text(
                        '${tripStatusLabel(s)} ${byStatus[s]!.length}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                selected: {_status},
                onSelectionChanged: (s) => setState(() => _status = s.first),
              ),
            ],
          ),
        ),
      ),
      if (shown.isEmpty)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          sliver: SliverToBoxAdapter(
            child: Text(
              _status == 'Active'
                  ? 'No active trips. Tap New trip to start one.'
                  : 'No ${tripStatusLabel(_status).toLowerCase()} trips.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMediumOf(context).copyWith(
                color: AppDesign.textSecondaryOf(context),
              ),
            ),
          ),
        )
      else
        SliverPadding(
          // Bottom space so the New trip button never covers the last card.
          padding: const EdgeInsets.fromLTRB(
            AppDesign.screenHorizontalPadding,
            0,
            AppDesign.screenHorizontalPadding,
            96,
          ),
          sliver: SliverList.builder(
            itemCount: shown.length,
            itemBuilder: (context, i) => TripCard(trip: shown[i]),
          ),
        ),
    ];
  }

  Widget _emptyState(BuildContext context) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 96),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.luggage_outlined,
              size: 56,
              color: Theme.of(context).colorScheme.primary,
            ),
            const Gap(16),
            Text(
              'No trips yet',
              style: AppTextStyles.headline2Of(context).copyWith(fontSize: 20),
            ),
            const Gap(8),
            Text(
              'Create a trip, then add expenses by scanning or sharing bills. '
              'Expenza builds the Excel and PDF reports for you.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMediumOf(context).copyWith(
                color: AppDesign.textSecondaryOf(context),
              ),
            ),
            const Gap(24),
            FilledButton.icon(
              onPressed: () => showTripFormSheet(context),
              icon: const Icon(Icons.add),
              label: const Text('Create your first trip'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Money-first summary: spend on active trips and the amount awaiting
/// reimbursement on submitted trips.
class _MoneySummary extends ConsumerWidget {
  final List<Trip> activeTrips;
  final List<Trip> submittedTrips;

  const _MoneySummary({required this.activeTrips, required this.submittedTrips});

  double _sum(WidgetRef ref, List<Trip> trips) => trips
      .where((t) => t.id != null)
      .fold(0.0, (sum, t) => sum + ref.watch(tripTotalAmountProvider(t.id!)));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = _sum(ref, activeTrips);
    final submitted = _sum(ref, submittedTrips);
    return Container(
      decoration: BoxDecoration(
        color: AppDesign.surfaceElevatedOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppDesign.borderOf(context)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 14),
      // No IntrinsicHeight / fixed heights: each half sizes to its own
      // content, so wrapped labels or large text can never overflow.
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _SummaryItem(
              label: 'Spent on active trips',
              amount: formatInr(active),
              detail: activeTrips.length == 1 ? '1 trip' : '${activeTrips.length} trips',
              color: tripStatusColor(context, 'Active'),
            ),
          ),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: AppDesign.borderOf(context))),
              ),
              child: _SummaryItem(
                label: 'Awaiting reimbursement',
                amount: formatInr(submitted),
                detail: submittedTrips.length == 1 ? '1 trip' : '${submittedTrips.length} trips',
                color: tripStatusColor(context, 'In-process'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryItem extends StatelessWidget {
  final String label;
  final String amount;
  final String detail;
  final Color color;

  const _SummaryItem({
    required this.label,
    required this.amount,
    required this.detail,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.captionOf(context),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const Gap(4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              amount,
              style: AppTextStyles.headline2Of(context).copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
          Text(detail, style: AppTextStyles.captionOf(context)),
        ],
      ),
    );
  }
}
