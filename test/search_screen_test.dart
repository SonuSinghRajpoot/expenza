import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:field_expense_manager/data/repositories/trip_repository.dart';
import 'package:field_expense_manager/models/expense.dart';
import 'package:field_expense_manager/models/trip.dart';
import 'package:field_expense_manager/providers/trip_provider.dart';
import 'package:field_expense_manager/screens/search/search_screen.dart';

Trip _trip(int id, String name) => Trip(
      id: id,
      name: name,
      cities: const [],
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 6),
      status: 'Active',
      lastModifiedAt: DateTime(2026, 12, 1),
    );

Expense _e(int id, int tripId, String sub, String city, double amount, {String? notes}) => Expense(
      id: id,
      tripId: tripId,
      head: 'Food',
      subHead: sub,
      startDate: DateTime(2026, 12, id),
      endDate: DateTime(2026, 12, id),
      city: city,
      amount: amount,
      notes: notes,
      createdAt: DateTime(2026, 12, 1),
    );

class _Repo extends TripRepository {
  final trips = [_trip(1, 'Delhi visit'), _trip(2, 'Goa trip')];
  final expenses = [
    _e(1, 1, 'Lunch', 'Delhi', 450, notes: 'Client lunch'),
    _e(2, 2, 'Dinner', 'Panaji', 1200),
    _e(3, 2, 'Cab', 'Panaji', 350),
  ];

  @override
  Future<List<Trip>> getTrips() async => trips;
  @override
  Future<List<Expense>> getAllExpenses() async => expenses;
  @override
  Future<List<Expense>> getExpenses(int tripId, {int? limit, int? offset}) async =>
      expenses.where((e) => e.tripId == tripId).toList();
}

Future<void> _pump(WidgetTester tester, {Trip? trip}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [tripRepositoryProvider.overrideWithValue(_Repo())],
    child: MaterialApp(home: SearchScreen(trip: trip)),
  ));
  await tester.pumpAndSettle();
}

void main() {
  test('every word must match some field', () {
    expect(searchMatches('client delhi', ['Lunch', 'Delhi', 'Client lunch']), isTrue);
    expect(searchMatches('client goa', ['Lunch', 'Delhi', 'Client lunch']), isFalse);
    expect(searchMatches('LUNCH', ['lunch']), isTrue);
  });

  testWidgets('finds trips by name and expenses by city, notes or amount', (tester) async {
    await _pump(tester);
    expect(find.textContaining('Find a trip'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'goa');
    await tester.pumpAndSettle();
    expect(find.text('Trips'), findsOneWidget);
    expect(find.text('Goa trip'), findsWidgets); // the trip, and as context on its expenses
    expect(find.text('2 expenses'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '1,200');
    await tester.pumpAndSettle();
    expect(find.text('1 expense'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'client');
    await tester.pumpAndSettle();
    expect(find.text('Lunch'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing matches'), findsOneWidget);
  });

  testWidgets('scoped to a trip: only its expenses, no trip results', (tester) async {
    await _pump(tester, trip: _trip(2, 'Goa trip'));
    await tester.enterText(find.byType(TextField), 'panaji');
    await tester.pumpAndSettle();
    expect(find.text('Trips'), findsNothing);
    expect(find.text('2 expenses'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'lunch');
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing matches'), findsOneWidget);
  });
}
