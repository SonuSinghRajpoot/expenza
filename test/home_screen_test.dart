import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:field_expense_manager/models/expense.dart';
import 'package:field_expense_manager/models/trip.dart';
import 'package:field_expense_manager/providers/trip_provider.dart';
import 'package:field_expense_manager/screens/dashboard/expenses_list_screen.dart';
import 'package:field_expense_manager/screens/dashboard/trip_card.dart';

List<Trip> _trips = [];

class _Trips extends TripListNotifier {
  @override
  Future<List<Trip>> build() async => _trips;
}

class _Expenses extends ExpensesNotifier {
  _Expenses(super.tripId);
  @override
  Future<List<Expense>> build() async => [
        Expense(
          id: tripId * 10,
          tripId: tripId,
          head: 'Food',
          subHead: 'Lunch',
          startDate: DateTime(2026, 12, 2),
          endDate: DateTime(2026, 12, 2),
          city: 'Delhi',
          amount: 1000.0 * tripId,
          billPaths: const ['a.jpg'],
          createdAt: DateTime(2026, 12, 2),
        ),
        Expense(
          id: tripId * 10 + 1,
          tripId: tripId,
          head: 'Travel',
          subHead: 'Cab',
          startDate: DateTime(2026, 12, 3),
          endDate: DateTime(2026, 12, 3),
          city: 'Delhi',
          amount: 250,
          createdAt: DateTime(2026, 12, 3),
        ),
      ];
}

Trip _trip(int id, String name, String status) => Trip(
      id: id,
      name: name,
      cities: const ['Delhi', 'Gurugram'],
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 6),
      status: status,
      lastModifiedAt: DateTime(2026, 12, 1),
    );

Future<void> _pump(WidgetTester tester, {double textScale = 1.0}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      tripListProvider.overrideWith(_Trips.new),
      for (final t in _trips) expensesProvider(t.id!).overrideWith(() => _Expenses(t.id!)),
    ],
    child: MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 780),
          textScaler: TextScaler.linear(textScale),
        ),
        child: const ExpensesScreen(),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('summary shows money, tabs show counts, cards show footer', (tester) async {
    _trips = [_trip(1, 'Delhi visit', 'Active'), _trip(2, 'Mumbai audit', 'In-process')];
    await _pump(tester);

    expect(find.text('My trips'), findsWidgets);
    expect(find.text('Spent on active trips'), findsOneWidget);
    expect(find.text('₹1,250'), findsWidgets); // active: 1000 + 250
    expect(find.text('Awaiting reimbursement'), findsOneWidget);
    expect(find.text('₹2,250'), findsOneWidget); // submitted: 2000 + 250
    expect(find.text('Active 1'), findsOneWidget);
    expect(find.text('Submitted 1'), findsOneWidget);
    expect(find.text('Settled 0'), findsOneWidget);

    // Only active trips are listed until another tab is chosen.
    expect(find.text('Delhi visit'), findsOneWidget);
    expect(find.text('Mumbai audit'), findsNothing);
    expect(find.text('1–6 Dec 2026 · 6 days'), findsOneWidget);
    expect(find.text('2 expenses'), findsOneWidget);
    expect(find.text('1 without bill'), findsOneWidget);

    await tester.tap(find.text('Submitted 1'));
    await tester.pumpAndSettle();
    expect(find.text('Mumbai audit'), findsOneWidget);
    expect(find.text('Delhi visit'), findsNothing);

    await tester.tap(find.text('Settled 0'));
    await tester.pumpAndSettle();
    expect(find.text('No settled trips.'), findsOneWidget);
  });

  testWidgets('no trips: helpful empty state with a create button', (tester) async {
    _trips = [];
    await _pump(tester);
    expect(find.text('No trips yet'), findsOneWidget);
    expect(find.text('Create your first trip'), findsOneWidget);
    expect(find.text('Spent on active trips'), findsNothing);
  });

  testWidgets('large text (1.5x) does not overflow', (tester) async {
    _trips = [
      _trip(1, 'A very long trip name for the quarterly client review in Gurugram', 'Active'),
      _trip(2, 'Mumbai audit', 'In-process'),
    ];
    await _pump(tester, textScale: 1.5);
    expect(tester.takeException(), isNull);
    expect(find.byType(TripCard), findsOneWidget);
  });

  test('trip date formatting', () {
    expect(formatTripDates(DateTime(2026, 12, 1), DateTime(2026, 12, 6)), '1–6 Dec 2026 · 6 days');
    expect(formatTripDates(DateTime(2026, 11, 28), DateTime(2026, 12, 3)), '28 Nov – 3 Dec 2026 · 6 days');
    expect(formatTripDates(DateTime(2026, 12, 1), DateTime(2026, 12, 1)), '1 Dec 2026 · 1 day');
    expect(formatTripDates(DateTime(2026, 12, 1), null), 'From 1 Dec 2026 · ongoing');
  });
}
