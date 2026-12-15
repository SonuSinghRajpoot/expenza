import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../../models/expense.dart';
import '../../models/trip.dart';
import '../../providers/trip_provider.dart';
import '../dashboard/trip_card.dart' show formatInr, formatTripDates, TripStatusPill;
import '../expense_form/expense_detail_view.dart';
import '../trip_details/trip_details_screen.dart';
import '../trip_details/widgets/trip_list_items.dart';

/// Whether every word of [query] appears somewhere in [fields] (any case).
bool searchMatches(String query, Iterable<String?> fields) {
  final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  final text = fields.whereType<String>().join(' ').toLowerCase();
  return words.every(text.contains);
}

/// Search trips and expenses: by trip name, category, city, notes or amount.
/// With [trip], searches only that trip's expenses.
class SearchScreen extends ConsumerStatefulWidget {
  final Trip? trip;

  const SearchScreen({super.key, this.trip});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  late final Future<({List<Trip> trips, List<Expense> expenses})> _data = _load();
  String _query = '';

  Future<({List<Trip> trips, List<Expense> expenses})> _load() async {
    final repository = ref.read(tripRepositoryProvider);
    final trip = widget.trip;
    if (trip != null) {
      return (trips: [trip], expenses: await repository.getExpenses(trip.id!));
    }
    return (trips: await repository.getTrips(), expenses: await repository.getAllExpenses());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static List<String?> _expenseFields(Expense e, Trip? trip) => [
        e.head,
        e.subHead,
        e.city,
        e.toCity,
        e.notes,
        trip?.name,
        formatInr(e.amount),
        e.amount.toStringAsFixed(e.amount == e.amount.roundToDouble() ? 0 : 2),
        formatDayHeader(e.startDate),
      ];

  @override
  Widget build(BuildContext context) {
    final scoped = widget.trip != null;
    return Scaffold(
      backgroundColor: AppDesign.surfaceOf(context),
      appBar: AppBar(
        backgroundColor: AppDesign.surfaceOf(context),
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: scoped ? 'Search ${widget.trip!.name}' : 'Search trips and expenses',
            border: InputBorder.none,
            filled: false,
          ),
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        actions: [
          if (_query.isNotEmpty)
            IconButton(
              tooltip: 'Clear',
              icon: const Icon(Icons.close),
              onPressed: () => setState(() {
                _controller.clear();
                _query = '';
              }),
            ),
        ],
      ),
      body: FutureBuilder(
        future: _data,
        builder: (context, snap) {
          final data = snap.data;
          if (data == null) {
            return snap.hasError
                ? const _Message(icon: Icons.error_outline, text: "Couldn't load your trips.")
                : const Center(child: CircularProgressIndicator());
          }
          if (_query.isEmpty) {
            return _Message(
              icon: Icons.search,
              text: scoped
                  ? 'Find an expense by category, city, notes or amount.'
                  : 'Find a trip by name, or an expense by category, city, notes or amount.',
            );
          }
          final tripById = {for (final t in data.trips) t.id: t};
          final trips = scoped ? const <Trip>[] : data.trips.where((t) => searchMatches(_query, [t.name])).toList();
          final expenses = data.expenses.where((e) => searchMatches(_query, _expenseFields(e, tripById[e.tripId]))).toList();
          if (trips.isEmpty && expenses.isEmpty) {
            return _Message(icon: Icons.search_off, text: 'Nothing matches "$_query".');
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(
              AppDesign.screenHorizontalPadding,
              8,
              AppDesign.screenHorizontalPadding,
              32,
            ),
            children: [
              if (trips.isNotEmpty) ...[
                _Header('Trips'),
                for (var i = 0; i < trips.length; i++)
                  ListCardSegment(
                    isFirst: i == 0,
                    isLast: i == trips.length - 1,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => TripDetailsScreen(trip: trips[i])),
                    ),
                    child: ListTile(
                      leading: const Icon(Icons.luggage_outlined),
                      title: Text(trips[i].name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(formatTripDates(trips[i].startDate, trips[i].endDate)),
                      trailing: TripStatusPill(status: trips[i].status),
                    ),
                  ),
              ],
              if (expenses.isNotEmpty) ...[
                _Header(expenses.length == 1 ? '1 expense' : '${expenses.length} expenses'),
                for (var i = 0; i < expenses.length; i++)
                  ExpenseListItemWidget(
                    key: ValueKey('result_${expenses[i].id}'),
                    expense: expenses[i],
                    isFirst: i == 0,
                    isLast: i == expenses.length - 1,
                    showDate: true,
                    context2: scoped ? null : tripById[expenses[i].tripId]?.name,
                    onTap: () {
                      final trip = tripById[expenses[i].tripId];
                      if (trip == null) return;
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ExpenseDetailViewScreen(expense: expenses[i], trip: trip),
                        ),
                      );
                    },
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String text;
  const _Header(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        text,
        style: AppTextStyles.bodyMediumOf(context).copyWith(
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Message({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: AppDesign.textTertiaryOf(context)),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMediumOf(context).copyWith(color: AppDesign.textSecondaryOf(context)),
            ),
          ],
        ),
      ),
    );
  }
}
