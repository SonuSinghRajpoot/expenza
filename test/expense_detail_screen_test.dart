import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:field_expense_manager/data/repositories/trip_repository.dart';
import 'package:field_expense_manager/models/expense.dart';
import 'package:field_expense_manager/providers/trip_provider.dart';
import 'package:field_expense_manager/models/trip.dart';
import 'package:field_expense_manager/screens/expense_form/expense_detail_view.dart';

Trip _trip(String status) => Trip(
      id: 1,
      name: 'Delhi visit',
      cities: const ['Delhi'],
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 6),
      status: status,
      lastModifiedAt: DateTime(2026, 12, 1),
    );

Expense _expense({
  String head = 'Travel',
  String? sub = 'Cab',
  DateTime? end,
  String? toCity = 'Gurugram',
  int? pax,
  String? notes,
  List<String> bills = const [],
}) =>
    Expense(
      id: 5,
      tripId: 1,
      head: head,
      subHead: sub,
      startDate: DateTime(2026, 12, 1),
      endDate: end ?? DateTime(2026, 12, 1),
      city: 'Delhi',
      toCity: toCity,
      pax: pax,
      amount: 1250,
      notes: notes,
      billPaths: bills,
      createdAt: DateTime(2026, 12, 1, 16, 15),
    );

Future<List<Object?>> _pump(WidgetTester tester, Expense e, Trip trip, {double textScale = 1.0, TripRepository? repo}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final popped = <Object?>[];
  await tester.pumpWidget(ProviderScope(
    overrides: [if (repo != null) tripRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: MediaQuery(
        data: MediaQueryData(size: const Size(360, 780), textScaler: TextScaler.linear(textScale)),
        child: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  popped.add(await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(builder: (_) => ExpenseDetailViewScreen(expense: e, trip: trip)),
                  ));
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return popped;
}

void main() {
  test('date formats', () {
    expect(formatExpenseDates(_expense()), 'Tue, 1 Dec 2026');
    expect(
      formatExpenseDates(_expense(head: 'Accommodation', end: DateTime(2026, 12, 3))),
      '1–3 Dec 2026 · 2 nights',
    );
    expect(formatExpenseDates(_expense(end: DateTime(2026, 12, 3))), '1–3 Dec 2026 · 3 days');
  });

  testWidgets('active trip: header, details, no-bill card, edit pops true', (tester) async {
    final popped = await _pump(tester, _expense(pax: 2), _trip('Active'));
    expect(find.text('Cab'), findsOneWidget);
    expect(find.text('Travel'), findsOneWidget);
    expect(find.text('₹1,250'), findsOneWidget);
    expect(find.text('Delhi → Gurugram'), findsOneWidget);
    expect(find.text('2 people'), findsOneWidget);
    expect(find.text('No remark'), findsOneWidget);
    expect(find.text('No bill attached'), findsOneWidget);
    expect(find.text('Add bill'), findsOneWidget);
    expect(find.byTooltip('More options'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Added 1 Dec 2026, 4:15 PM'), 200);
    expect(find.text('Added 1 Dec 2026, 4:15 PM'), findsOneWidget);
    await tester.tap(find.text('Edit expense'));
    await tester.pumpAndSettle();
    expect(popped, [true]);
  });

  testWidgets('submitted trip is read-only', (tester) async {
    await _pump(tester, _expense(notes: 'Airport drop'), _trip('In-process'));
    expect(find.text('Airport drop'), findsOneWidget);
    expect(find.textContaining('Reopen the trip to change this expense'), findsOneWidget);
    expect(find.text('Edit expense'), findsNothing);
    expect(find.text('Add bill'), findsNothing);
    expect(find.byTooltip('More options'), findsNothing);
  });

  testWidgets('delete removes at once and offers Undo', (tester) async {
    final repo = _FakeRepo([_expense()]);
    await _pump(tester, _expense(), _trip('Active'), repo: repo);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete expense'));
    await tester.pumpAndSettle();
    expect(find.text('Delete expense?'), findsNothing);
    expect(repo.expenses, isEmpty);
    expect(find.text('Expense deleted'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(repo.expenses.map((e) => e.id), [5]);
  });

  testWidgets('missing bill files are flagged and open the viewer', (tester) async {
    await _pump(tester, _expense(bills: const ['/nope/a.jpg', '/nope/b.pdf']), _trip('Active'));
    await tester.scrollUntilVisible(find.textContaining('files not found'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Bills · 2'), findsOneWidget);
    expect(find.text('2 files not found on this phone. Re-attach them in Edit.'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Bills · 2'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    expect(find.text('Bill 2 of 2'), findsOneWidget);
    expect(find.text('File not found'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Bills · 2'), findsOneWidget);
  });

  testWidgets('large text (1.5x) does not overflow', (tester) async {
    await _pump(
      tester,
      _expense(head: 'Accommodation', sub: 'Hotel', end: DateTime(2026, 12, 3), pax: 3, notes: 'Two rooms'),
      _trip('Settled'),
      textScale: 1.5,
    );
    expect(tester.takeException(), isNull);
  });
}

/// In-memory repository for the expense calls the screen makes.
class _FakeRepo extends TripRepository {
  _FakeRepo(this.expenses);
  final List<Expense> expenses;

  @override
  Future<List<Expense>> getExpenses(int tripId, {int? limit, int? offset}) async =>
      expenses.where((e) => e.tripId == tripId).toList();

  @override
  Future<void> deleteExpense(int id) async => expenses.removeWhere((e) => e.id == id);

  @override
  Future<void> restoreExpenses(List<Expense> list) async => expenses.addAll(list);
}
