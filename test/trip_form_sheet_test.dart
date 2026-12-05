import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:field_expense_manager/models/expense.dart';
import 'package:field_expense_manager/models/trip.dart';
import 'package:field_expense_manager/providers/trip_provider.dart';
import 'package:field_expense_manager/screens/dashboard/widgets/trip_form_sheet.dart';

final _saved = <Trip>[];

class _FakeTrips extends TripListNotifier {
  @override
  Future<List<Trip>> build() async => [];
  @override
  Future<void> addTrip(Trip trip) async => _saved.add(trip);
  @override
  Future<void> updateTrip(Trip trip) async => _saved.add(trip);
}

class _FakeExpenses extends ExpensesNotifier {
  _FakeExpenses(super.tripId);
  @override
  Future<List<Expense>> build() async => [
        Expense(
          id: 1,
          tripId: tripId,
          head: 'Food',
          subHead: 'Lunch',
          startDate: DateTime(2026, 11, 5),
          endDate: DateTime(2026, 11, 5),
          city: 'Pune',
          amount: 300,
          createdAt: DateTime(2026, 11, 5),
        ),
      ];
}

Future<void> _open(WidgetTester tester, {Trip? trip}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      tripListProvider.overrideWith(_FakeTrips.new),
      expensesProvider(9).overrideWith(() => _FakeExpenses(9)),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            onPressed: () => showTripFormSheet(context, trip: trip),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(_saved.clear);

  testWidgets('new trip: name and dates only, no city field', (tester) async {
    await _open(tester);
    expect(find.text('New Trip'), findsOneWidget);
    expect(find.text('Trip name'), findsOneWidget);
    expect(find.text('Trip dates'), findsOneWidget);
    expect(find.text('1 day'), findsOneWidget);
    expect(find.textContaining('City'), findsNothing);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Create Trip'), findsOneWidget);
  });

  testWidgets('name is required; create saves name and dates', (tester) async {
    await _open(tester);
    await tester.tap(find.text('Create Trip'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a trip name'), findsOneWidget);
    expect(_saved, isEmpty);

    await tester.enterText(find.byType(TextFormField), 'Delhi visit');
    await tester.tap(find.text('Create Trip'));
    await tester.pumpAndSettle();
    expect(_saved.single.name, 'Delhi visit');
    expect(_saved.single.endDate, isNotNull);
    expect(_saved.single.cities, isEmpty);
    expect(find.text('New Trip'), findsNothing); // sheet closed
  });

  testWidgets('"End date not decided yet" saves an open-ended trip', (tester) async {
    await _open(tester);
    await tester.enterText(find.byType(TextFormField), 'Ongoing');
    await tester.tap(find.text('End date not decided yet'));
    await tester.pumpAndSettle();
    expect(find.textContaining('From '), findsOneWidget);
    await tester.tap(find.text('Create Trip'));
    await tester.pumpAndSettle();
    expect(_saved.single.endDate, isNull);
  });

  testWidgets('edit keeps cities and blocks dates that exclude expenses', (tester) async {
    final trip = Trip(
      id: 9,
      name: 'Pune visit',
      cities: const ['Pune'],
      startDate: DateTime(2026, 11, 6), // expense on 5 Nov is before this
      endDate: DateTime(2026, 11, 10),
      lastModifiedAt: DateTime(2026, 11, 1),
    );
    await _open(tester, trip: trip);
    expect(find.text('Edit Trip'), findsOneWidget);
    await tester.tap(find.text('Save Trip'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 expense is outside these dates'), findsOneWidget);
    expect(_saved, isEmpty);
  });

  testWidgets('edit with valid dates saves and keeps cities', (tester) async {
    final trip = Trip(
      id: 9,
      name: 'Pune visit',
      cities: const ['Pune'],
      startDate: DateTime(2026, 11, 1),
      endDate: DateTime(2026, 11, 10),
      lastModifiedAt: DateTime(2026, 11, 1),
    );
    await _open(tester, trip: trip);
    await tester.tap(find.text('Save Trip'));
    await tester.pumpAndSettle();
    expect(_saved.single.cities, ['Pune']);
    expect(_saved.single.id, 9);
  });
}
