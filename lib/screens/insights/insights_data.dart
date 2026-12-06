import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/expense_constants.dart';
import '../../models/expense.dart';
import '../../models/trip.dart';
import '../../providers/trip_provider.dart';

/// One expense with the trip it belongs to.
typedef TripExpense = ({Trip trip, Expense expense});

/// Every expense of every trip, from the same per-trip providers the rest of
/// the app uses, so Insights updates whenever an expense changes.
final allTripExpensesProvider = Provider<AsyncValue<List<TripExpense>>>((ref) {
  final tripsAsync = ref.watch(tripListProvider);
  return tripsAsync.whenData((trips) {
    final out = <TripExpense>[];
    for (final trip in trips) {
      if (trip.id == null) continue;
      final expenses = ref.watch(expensesProvider(trip.id!));
      if (expenses.hasError) throw expenses.error!;
      for (final e in expenses.value ?? const <Expense>[]) {
        out.add((trip: trip, expense: e));
      }
    }
    return out;
  });
});

/// True while any trip's expenses are still loading the first time.
final allTripExpensesLoadingProvider = Provider<bool>((ref) {
  final trips = ref.watch(tripListProvider);
  if (trips.isLoading && !trips.hasValue) return true;
  for (final t in trips.value ?? const <Trip>[]) {
    if (t.id == null) continue;
    final e = ref.watch(expensesProvider(t.id!));
    if (e.isLoading && !e.hasValue) return true;
  }
  return false;
});

enum InsightPeriodKind { allTime, thisMonth, thisQuarter, financialYear, custom }

/// The period an analysis covers. Quarters and years follow India's
/// financial year (April–March). Expenses count by their start date.
@immutable
class InsightPeriod {
  final InsightPeriodKind kind;
  final DateTimeRange? customRange;

  const InsightPeriod(this.kind, [this.customRange]);
  const InsightPeriod.allTime() : this(InsightPeriodKind.allTime);

  /// The date range (inclusive, whole days) for [now], or null for all time.
  DateTimeRange? range(DateTime now) {
    final today = DateUtils.dateOnly(now);
    switch (kind) {
      case InsightPeriodKind.allTime:
        return null;
      case InsightPeriodKind.thisMonth:
        return DateTimeRange(start: DateTime(today.year, today.month), end: DateTime(today.year, today.month + 1, 0));
      case InsightPeriodKind.thisQuarter:
        // FY quarters: Apr–Jun, Jul–Sep, Oct–Dec, Jan–Mar.
        final startMonth = ((today.month - 1) ~/ 3) * 3 + 1;
        return DateTimeRange(start: DateTime(today.year, startMonth), end: DateTime(today.year, startMonth + 3, 0));
      case InsightPeriodKind.financialYear:
        final fyStart = today.month >= 4 ? today.year : today.year - 1;
        return DateTimeRange(start: DateTime(fyStart, 4), end: DateTime(fyStart + 1, 3, 31));
      case InsightPeriodKind.custom:
        return customRange;
    }
  }

  bool contains(DateTime date, DateTime now) {
    final r = range(now);
    if (r == null) return true;
    final d = DateUtils.dateOnly(date);
    return !d.isBefore(DateUtils.dateOnly(r.start)) && !d.isAfter(DateUtils.dateOnly(r.end));
  }

  /// Chip label, e.g. "This month", "FY 2026–27", "1 Oct – 15 Nov 2026".
  String label(DateTime now) {
    switch (kind) {
      case InsightPeriodKind.allTime:
        return 'All time';
      case InsightPeriodKind.thisMonth:
        return 'This month';
      case InsightPeriodKind.thisQuarter:
        return 'This quarter';
      case InsightPeriodKind.financialYear:
        final r = range(now)!;
        return 'FY ${r.start.year}–${(r.end.year % 100).toString().padLeft(2, '0')}';
      case InsightPeriodKind.custom:
        return formatRange(customRange!);
    }
  }

  /// "1 Oct – 31 Dec 2026" (years shown only where needed).
  static String formatRange(DateTimeRange r) {
    final s = r.start, e = r.end;
    if (s.year == e.year) {
      if (DateUtils.isSameDay(s, e)) return DateFormat('d MMM yyyy').format(s);
      return '${DateFormat('d MMM').format(s)} – ${DateFormat('d MMM yyyy').format(e)}';
    }
    return '${DateFormat('d MMM yyyy').format(s)} – ${DateFormat('d MMM yyyy').format(e)}';
  }

  @override
  bool operator ==(Object other) => other is InsightPeriod && other.kind == kind && other.customRange == customRange;

  @override
  int get hashCode => Object.hash(kind, customRange);
}

/// Which trips and which period an analysis covers. [tripIds] null means
/// all trips.
@immutable
class InsightScope {
  final Set<int>? tripIds;
  final InsightPeriod period;

  const InsightScope({this.tripIds, this.period = const InsightPeriod.allTime()});

  InsightScope copyWith({Set<int>? tripIds, bool allTrips = false, InsightPeriod? period}) =>
      InsightScope(tripIds: allTrips ? null : (tripIds ?? this.tripIds), period: period ?? this.period);

  bool includes(TripExpense te, DateTime now) =>
      (tripIds == null || tripIds!.contains(te.trip.id)) && period.contains(te.expense.startDate, now);
}

/// Name used for an expense without a sub-category.
const String otherSubHead = 'Other';

String subHeadOf(Expense e) {
  final s = e.subHead?.trim() ?? '';
  return s.isEmpty ? otherSubHead : s;
}

class SubHeadTotal {
  final String name;
  double amount = 0;
  int count = 0;
  SubHeadTotal(this.name);
}

class HeadTotal {
  final String head;
  double amount = 0;
  int count = 0;
  final Map<String, SubHeadTotal> _subs = {};
  HeadTotal(this.head);

  /// Sub-categories, largest first.
  List<SubHeadTotal> get subHeads => _subs.values.toList()..sort((a, b) => b.amount.compareTo(a.amount));
}

/// Totals for a set of expenses.
class InsightSummary {
  final List<TripExpense> items;
  final double total;
  final int tripCount;
  final int dayCount;
  final double withoutBillAmount;
  final int withoutBillCount;

  /// Categories with spending, largest first.
  final List<HeadTotal> heads;

  InsightSummary._({
    required this.items,
    required this.total,
    required this.tripCount,
    required this.dayCount,
    required this.withoutBillAmount,
    required this.withoutBillCount,
    required this.heads,
  });

  int get expenseCount => items.length;
  bool get isEmpty => items.isEmpty;

  /// Spend per day with expenses (each day an expense covers counts once).
  double get perDay => dayCount == 0 ? 0 : total / dayCount;

  factory InsightSummary.of(List<TripExpense> items) {
    var total = 0.0, noBill = 0.0;
    var noBillCount = 0;
    final trips = <int?>{};
    final days = <DateTime>{};
    final heads = <String, HeadTotal>{};
    for (final te in items) {
      final e = te.expense;
      total += e.amount;
      trips.add(te.trip.id);
      if (e.billPaths.isEmpty) {
        noBill += e.amount;
        noBillCount++;
      }
      var d = DateUtils.dateOnly(e.startDate);
      final end = DateUtils.dateOnly(e.endDate.isBefore(e.startDate) ? e.startDate : e.endDate);
      // Guard against bad data spanning years.
      for (var i = 0; i < 366 && !d.isAfter(end); i++) {
        days.add(d);
        d = DateTime(d.year, d.month, d.day + 1);
      }
      final h = heads.putIfAbsent(e.head, () => HeadTotal(e.head));
      h.amount += e.amount;
      h.count++;
      final s = h._subs.putIfAbsent(subHeadOf(e), () => SubHeadTotal(subHeadOf(e)));
      s.amount += e.amount;
      s.count++;
    }
    final order = ExpenseConstants.heads;
    final sorted = heads.values.toList()
      ..sort((a, b) {
        final c = b.amount.compareTo(a.amount);
        return c != 0 ? c : order.indexOf(a.head).compareTo(order.indexOf(b.head));
      });
    return InsightSummary._(
      items: items,
      total: total,
      tripCount: trips.length,
      dayCount: days.length,
      withoutBillAmount: noBill,
      withoutBillCount: noBillCount,
      heads: sorted,
    );
  }
}
