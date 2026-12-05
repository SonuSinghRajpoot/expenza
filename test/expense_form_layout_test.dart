import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:field_expense_manager/models/expense.dart';
import 'package:field_expense_manager/models/trip.dart';
import 'package:field_expense_manager/providers/trip_provider.dart';
import 'package:field_expense_manager/screens/expense_form/expense_form.dart';

class _FakeTrips extends TripListNotifier {
  @override
  Future<List<Trip>> build() async => [
        Trip(
          id: 1,
          name: 'Delhi visit',
          cities: const ['Delhi'],
          startDate: DateTime(2026, 12, 1),
          endDate: DateTime(2026, 12, 10),
          lastModifiedAt: DateTime(2026, 12, 1),
        ),
      ];
}

Future<void> _pumpForm(WidgetTester tester, {Widget? screen}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [tripListProvider.overrideWith(_FakeTrips.new)],
      child: MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => screen ?? const ExpenseFormScreen(tripId: 1),
                  ),
                ),
                child: const Text('open form'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open form'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('form shows sections, chips, date and evidence controls', (tester) async {
    await _pumpForm(tester);

    for (final section in ['AMOUNT', 'CATEGORY', 'WHEN & WHERE', 'NOTES', 'EVIDENCE']) {
      expect(find.text(section), findsOneWidget, reason: section);
    }
    // Six head chips; Food (the default) shows its sub-heads.
    expect(find.widgetWithText(ChoiceChip, 'Travel'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Subscription'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Lunch'), findsOneWidget);
    expect(find.text('Spans multiple days'), findsOneWidget);
    expect(find.text('Scan'), findsOneWidget);
    expect(find.text('Gallery'), findsOneWidget);
    expect(find.text('PDF'), findsOneWidget);
    expect(find.text('Save Expense'), findsOneWidget);
    expect(find.byType(CloseButton), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Cancel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Accommodation shows a check-in/check-out range', (tester) async {
    await _pumpForm(tester);
    final stay = find.widgetWithText(ChoiceChip, 'Accommodation');
    await tester.ensureVisible(stay); // chips are one sideways-scrolling row
    await tester.pumpAndSettle();
    await tester.tap(stay);
    await tester.pumpAndSettle();
    expect(find.text('Check-in → Check-out'), findsOneWidget);
    expect(find.text('Spans multiple days'), findsNothing);
    expect(find.widgetWithText(ChoiceChip, 'Hotel'), findsOneWidget);
    expect(find.text('Pax (number of people)'), findsOneWidget);
  });

  testWidgets('Save validates amount and sub-head', (tester) async {
    await _pumpForm(tester);
    await tester.ensureVisible(find.text('Save Expense'));
    await tester.tap(find.text('Save Expense'));
    await tester.pumpAndSettle();
    expect(find.text('Required'), findsWidgets);
    expect(find.text('Choose a sub-head'), findsOneWidget);
  });

  testWidgets('closing after a change asks to discard', (tester) async {
    await _pumpForm(tester);
    await tester.enterText(find.byType(TextFormField).first, '250');
    await tester.pumpAndSettle();
    expect(find.text('₹250.00'), findsNothing); // amount is not repeated below
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byType(ExpenseFormScreen), findsOneWidget);
  });

  testWidgets('shared bills added to an existing expense: Close cancels and cleans up',
      (tester) async {
    final file = File('${Directory.systemTemp.path}/expenza_added_bill_test.jpg')
      ..writeAsBytesSync([0xFF, 0xD8, 0xFF]);
    final expense = Expense(
      id: 7,
      tripId: 1,
      head: 'Food',
      subHead: 'Lunch',
      startDate: DateTime(2026, 12, 2),
      endDate: DateTime(2026, 12, 2),
      city: 'Delhi',
      amount: 450,
      createdAt: DateTime(2026, 12, 2),
    );
    await _pumpForm(
      tester,
      screen: ExpenseFormScreen(tripId: 1, expense: expense, addedBillPaths: [file.path]),
    );
    expect(find.textContaining('shared bill'), findsNothing); // no note
    expect(find.text('Edit Expense'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(ExpenseFormScreen), findsNothing); // closed, no prompt
    expect(file.existsSync(), isFalse); // unsaved bill removed
  });
}
