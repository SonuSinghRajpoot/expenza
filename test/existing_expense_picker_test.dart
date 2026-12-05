import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:field_expense_manager/models/expense.dart';
import 'package:field_expense_manager/models/trip.dart';
import 'package:field_expense_manager/widgets/share_sheets.dart';

Expense _e(int id, String head, String? sub, DateTime day, double amount,
        {List<String> bills = const []}) =>
    Expense(
      id: id,
      tripId: 1,
      head: head,
      subHead: sub,
      startDate: day,
      endDate: day,
      city: 'Pune',
      amount: amount,
      billPaths: bills,
      createdAt: day,
    );

void main() {
  final trip = Trip(
    id: 1,
    name: 'Pune visit',
    cities: const ['Pune'],
    startDate: DateTime(2026, 11, 1),
    lastModifiedAt: DateTime(2026, 11, 1),
  );
  final expenses = [
    _e(1, 'Food', 'Lunch', DateTime(2026, 11, 2), 450, bills: ['a.jpg']),
    _e(2, 'Food', 'Dinner', DateTime(2026, 11, 3), 820),
    _e(3, 'Travel', 'Cab', DateTime(2026, 11, 3), 1234.5, bills: ['b.jpg', 'c.jpg']),
  ];

  Future<List<Expense>> pump(WidgetTester tester) async {
    final picked = <Expense>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ExistingExpensePicker(
          trip: trip,
          expenses: expenses,
          onSelected: picked.add,
        ),
      ),
    ));
    return picked;
  }

  testWidgets('rows grouped by date, newest first, with amount and bill status',
      (tester) async {
    await pump(tester);
    expect(find.text('TUE, 3 NOV 2026'), findsOneWidget);
    expect(find.text('MON, 2 NOV 2026'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('TUE, 3 NOV 2026')).dy,
      lessThan(tester.getTopLeft(find.text('MON, 2 NOV 2026')).dy),
    );
    expect(find.text('₹1,234.50'), findsOneWidget);
    expect(find.text('No bill'), findsOneWidget); // only Dinner has none
    // Filters start collapsed.
    expect(find.text('Category'), findsNothing);
  });

  testWidgets('filters expand, filter by category and sub-category', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    expect(find.text('Food (2)'), findsOneWidget);
    expect(find.text('Travel (1)'), findsOneWidget);

    await tester.tap(find.text('Food (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Cab'), findsNothing);
    expect(find.text('Lunch (1)'), findsOneWidget); // sub-category chips
    expect(find.text('Filters (1)'), findsOneWidget);

    await tester.tap(find.text('Dinner (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Lunch'), findsNothing);
    expect(find.text('Dinner'), findsOneWidget);

    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Cab'), findsOneWidget);
  });

  testWidgets('"without a bill first" puts bill-less expenses on top', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show expenses without a bill first'));
    await tester.pumpAndSettle();
    expect(find.text('WITHOUT A BILL'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Dinner')).dy,
      lessThan(tester.getTopLeft(find.text('Cab')).dy),
    );
  });

  testWidgets('tapping a row selects it', (tester) async {
    final picked = await pump(tester);
    await tester.tap(find.text('Cab'));
    expect(picked.single.id, 3);
  });
}
