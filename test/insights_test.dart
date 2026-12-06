import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:field_expense_manager/models/expense.dart';
import 'package:field_expense_manager/models/trip.dart';
import 'package:field_expense_manager/providers/trip_provider.dart';
import 'package:field_expense_manager/screens/insights/breakdown_chart.dart';
import 'package:field_expense_manager/screens/insights/insight_expenses_screen.dart';
import 'package:field_expense_manager/screens/insights/insight_subheads_screen.dart';
import 'package:field_expense_manager/screens/insights/insights_data.dart';
import 'package:field_expense_manager/screens/insights/insights_screen.dart';

final _now = DateTime(2026, 12, 6);

final _trips = [
  Trip(
    id: 1,
    name: 'Delhi visit',
    cities: const ['Delhi'],
    startDate: DateTime(2026, 12, 1),
    endDate: DateTime(2026, 12, 6),
    status: 'Active',
    lastModifiedAt: DateTime(2026, 12, 1),
  ),
  Trip(
    id: 2,
    name: 'Pune audit',
    cities: const ['Pune'],
    startDate: DateTime(2026, 5, 3),
    endDate: DateTime(2026, 5, 4),
    status: 'Settled',
    lastModifiedAt: DateTime(2026, 5, 5),
  ),
];

Expense _e(
  int id,
  int trip,
  String head,
  String? sub,
  double amount,
  DateTime day, {
  DateTime? end,
  bool bill = true,
}) => Expense(
  id: id,
  tripId: trip,
  head: head,
  subHead: sub,
  startDate: day,
  endDate: end ?? day,
  city: 'Delhi',
  amount: amount,
  billPaths: bill ? const ['a.jpg'] : const [],
  createdAt: day,
);

final _expenses = {
  1: [
    _e(1, 1, 'Travel', 'Cab', 400, DateTime(2026, 12, 2)),
    _e(2, 1, 'Travel', 'Flight', 6000, DateTime(2026, 12, 1)),
    _e(3, 1, 'Food', 'Lunch', 600, DateTime(2026, 12, 2), bill: false),
    _e(4, 1, 'Accommodation', 'Hotel', 5000, DateTime(2026, 12, 1), end: DateTime(2026, 12, 3)),
  ],
  2: [_e(5, 2, 'Travel', 'Cab', 1000, DateTime(2026, 5, 3)), _e(6, 2, 'Food', null, 300, DateTime(2026, 5, 4))],
};

class _Trips extends TripListNotifier {
  @override
  Future<List<Trip>> build() async => _trips;
}

class _Expenses extends ExpensesNotifier {
  _Expenses(super.tripId);
  @override
  Future<List<Expense>> build() async => _expenses[tripId]!;
}

List<TripExpense> get _all => [
  for (final t in _trips)
    for (final e in _expenses[t.id]!) (trip: t, expense: e),
];

Future<void> _pump(WidgetTester tester, {double textScale = 1.0}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tripListProvider.overrideWith(_Trips.new),
        for (final t in _trips) expensesProvider(t.id!).overrideWith(() => _Expenses(t.id!)),
      ],
      child: MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: MediaQuery(
          data: MediaQueryData(size: const Size(360, 780), textScaler: TextScaler.linear(textScale)),
          child: InsightsScreen(now: _now),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('periods (financial year April–March)', () {
    test('this quarter is Oct–Dec in December', () {
      final r = const InsightPeriod(InsightPeriodKind.thisQuarter).range(_now)!;
      expect(r.start, DateTime(2026, 10, 1));
      expect(r.end, DateTime(2026, 12, 31));
    });
    test('financial year runs April to March', () {
      final r = const InsightPeriod(InsightPeriodKind.financialYear).range(_now)!;
      expect(r.start, DateTime(2026, 4, 1));
      expect(r.end, DateTime(2027, 3, 31));
      expect(const InsightPeriod(InsightPeriodKind.financialYear).label(_now), 'FY 2026–27');
      final feb = const InsightPeriod(InsightPeriodKind.financialYear).range(DateTime(2027, 2, 10))!;
      expect(feb.start, DateTime(2026, 4, 1));
    });
    test('this month includes the last day', () {
      const p = InsightPeriod(InsightPeriodKind.thisMonth);
      expect(p.contains(DateTime(2026, 12, 31, 23), _now), isTrue);
      expect(p.contains(DateTime(2026, 11, 30), _now), isFalse);
    });
  });

  test('summary: totals, categories, sub-categories, days, bills', () {
    final s = InsightSummary.of(_all);
    expect(s.total, 13300);
    expect(s.expenseCount, 6);
    expect(s.tripCount, 2);
    // Dec 1–3 (hotel), Dec 2, May 3, May 4 → 5 distinct days.
    expect(s.dayCount, 5);
    expect(s.withoutBillAmount, 600);
    expect(s.heads.map((h) => h.head), ['Travel', 'Accommodation', 'Food']);
    final travel = s.heads.first;
    expect(travel.amount, 7400);
    expect(travel.subHeads.map((x) => '${x.name}:${x.amount.round()}'), ['Flight:6000', 'Cab:1400']);
    expect(s.heads.last.subHeads.map((x) => x.name), ['Lunch', otherSubHead]);
  });

  test('scope filters by trips and period', () {
    const onlyDelhi = InsightScope(tripIds: {1});
    expect(_all.where((te) => onlyDelhi.includes(te, _now)).length, 4);
    const thisMonth = InsightScope(period: InsightPeriod(InsightPeriodKind.thisMonth));
    expect(_all.where((te) => thisMonth.includes(te, _now)).length, 4);
  });

  testWidgets('screen: summary, donut, sub-category screen, expenses', (tester) async {
    await _pump(tester);
    expect(find.text('Insights'), findsWidgets);
    expect(find.text('All trips'), findsOneWidget);
    expect(find.text('All time'), findsOneWidget);
    expect(find.text('₹13,300'), findsWidgets); // summary + donut centre
    expect(find.text('₹600 in 1 expense without bill'), findsOneWidget);
    for (final label in ['Expenses', 'Trips', 'Per day', 'Days']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('5'), findsOneWidget); // distinct days
    expect(find.text('₹2,660'), findsOneWidget); // 13300 / 5
    expect(find.text('Travel'), findsOneWidget);
    expect(find.text('56%'), findsOneWidget); // 7400 / 13300

    // Tapping the top of the ring selects the first (largest) slice.
    final donut = tester.getRect(find.byType(BreakdownCard)).topCenter;
    await tester.tapAt(donut + const Offset(0, 24 + 14));
    await tester.pumpAndSettle();
    expect(find.text('Travel'), findsNWidgets(2)); // legend + centre
    expect(find.text('₹7,400'), findsNWidgets(2));

    final travelRow = find.ancestor(of: find.text('3 expenses'), matching: find.byType(InkWell)).first;
    await tester.ensureVisible(travelRow);
    await tester.pumpAndSettle();
    await tester.tap(travelRow);
    await tester.pumpAndSettle();
    expect(find.byType(InsightSubHeadsScreen), findsOneWidget);
    expect(find.text('Flight'), findsOneWidget);
    expect(find.text('Cab'), findsOneWidget);
    expect(find.text('81%'), findsOneWidget); // 6000 / 7400
    expect(find.text('All 3 Travel expenses'), findsOneWidget);

    await tester.tap(find.text('Cab'));
    await tester.pumpAndSettle();
    expect(find.byType(InsightExpensesScreen), findsOneWidget);
    expect(find.text('₹1,400'), findsWidgets);
    expect(find.text('Delhi visit'), findsOneWidget);
    expect(find.text('Pune audit'), findsOneWidget);
  });

  testWidgets('trip picker narrows the analysis', (tester) async {
    await _pump(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('Choose trips')));
    await tester.pumpAndSettle();
    expect(find.text('Choose trips'), findsOneWidget);
    await tester.tap(find.text('Pune audit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show 1 trip'));
    await tester.pumpAndSettle();
    expect(find.text('Delhi visit'), findsOneWidget); // chip label
    expect(find.text('₹12,000'), findsWidgets);
  });

  testWidgets('period filter narrows to this quarter', (tester) async {
    await _pump(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('Choose period')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('This quarter'));
    await tester.pumpAndSettle();
    expect(find.text('₹12,000'), findsWidgets);
  });

  testWidgets('large text (1.5x) does not overflow', (tester) async {
    await _pump(tester, textScale: 1.5);
    final travelRow = find.ancestor(of: find.text('Travel'), matching: find.byType(InkWell)).first;
    await tester.ensureVisible(travelRow);
    await tester.pumpAndSettle();
    await tester.tap(travelRow);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(InsightSubHeadsScreen), findsOneWidget);
  });
}
