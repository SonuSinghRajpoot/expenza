import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:field_expense_manager/data/repositories/trip_repository.dart';
import 'package:field_expense_manager/models/advance.dart';
import 'package:field_expense_manager/models/expense.dart';
import 'package:field_expense_manager/models/gemini_key.dart';
import 'package:field_expense_manager/providers/gemini_provider.dart';
import 'package:field_expense_manager/models/trip.dart';
import 'package:field_expense_manager/models/user_profile.dart';
import 'package:field_expense_manager/providers/trip_provider.dart';
import 'package:field_expense_manager/providers/user_provider.dart';
import 'package:field_expense_manager/screens/trip_details/trip_details_screen.dart';
import 'package:field_expense_manager/screens/trip_details/widgets/trip_list_items.dart';

List<Expense> _expenses = [];
List<Advance> _advances = [];
UserProfile? _profile;

class _Expenses extends ExpensesNotifier {
  _Expenses(super.tripId);
  @override
  Future<List<Expense>> build() async => _expenses;
}

class _Advances extends AdvancesNotifier {
  _Advances(super.tripId);
  @override
  Future<List<Advance>> build() async => _advances;
}

/// Keeps deletes and restores in [_expenses], like the database would.
class _Repo extends TripRepository {
  @override
  Future<List<Expense>> getExpenses(int tripId, {int? limit, int? offset}) async => List.of(_expenses);

  @override
  Future<void> deleteExpenses(List<int> ids) async => _expenses = _expenses.where((e) => !ids.contains(e.id)).toList();

  @override
  Future<void> restoreExpenses(List<Expense> list) async =>
      _expenses = [..._expenses, ...list]..sort((a, b) => a.id!.compareTo(b.id!));
}

class _NoKeys extends GeminiKeysNotifier {
  @override
  Future<List<GeminiKey>> build() async => const [];
}

class _Profile extends UserProfileNotifier {
  @override
  Future<UserProfile?> build() async => _profile;
}

Expense _e(int id, DateTime day, double amount, {bool bill = true, String sub = 'Lunch', String? notes}) => Expense(
      id: id,
      tripId: 1,
      head: 'Food',
      subHead: sub,
      startDate: day,
      endDate: day,
      city: 'Delhi',
      amount: amount,
      billPaths: bill ? const ['a.jpg'] : const [],
      notes: notes,
      createdAt: day,
    );

Trip _trip(String status) => Trip(
      id: 1,
      name: 'Delhi visit',
      cities: const ['Delhi', 'Gurugram'],
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 6),
      status: status,
      submittedAt: status == 'Active' ? null : DateTime(2026, 12, 7),
      lastModifiedAt: DateTime(2026, 12, 1),
    );

Future<void> _pump(WidgetTester tester, Trip trip, {double textScale = 1.0}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      expensesProvider(1).overrideWith(() => _Expenses(1)),
      advancesProvider(1).overrideWith(() => _Advances(1)),
      userProfileProvider.overrideWith(_Profile.new),
      tripRepositoryProvider.overrideWithValue(_Repo()),
      geminiKeysProvider.overrideWith(_NoKeys.new),
    ],
    child: MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: MediaQuery(
        data: MediaQueryData(size: const Size(360, 780), textScaler: TextScaler.linear(textScale)),
        child: TripDetailsScreen(trip: trip),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    _expenses = [
      _e(1, DateTime(2026, 12, 2), 1000, notes: 'Client lunch'),
      _e(2, DateTime(2026, 12, 2), 250, bill: false, sub: 'Cab'),
      _e(3, DateTime(2026, 12, 3), 500),
    ];
    _advances = [];
    _profile = null;
  });

  testWidgets('active trip: header, actions, summary, readiness, day groups', (tester) async {
    await _pump(tester, _trip('Active'));
    expect(find.text('Delhi visit'), findsWidgets);
    expect(find.text('1–6 Dec 2026 · 6 days'), findsOneWidget);
    expect(find.text('Delhi, Gurugram'), findsOneWidget);
    expect(find.text('Export'), findsOneWidget);
    expect(find.text('Submit trip'), findsOneWidget);
    expect(find.text('Spent'), findsOneWidget);
    expect(find.text('₹1,750'), findsOneWidget);
    expect(find.text('3 expenses'), findsOneWidget);
    expect(find.text('Advances'), findsOneWidget); // with + Add on active trips
    expect(find.text('Add'), findsOneWidget);
    expect(find.text('1 expense without bill'), findsOneWidget);
    expect(find.byType(DayHeader), findsNWidgets(2));
    expect(find.text('Wed, 2 Dec'), findsOneWidget);
    expect(find.text('₹1,250'), findsNothing); // no day totals
    expect(find.byType(NoBillChip), findsOneWidget);
    expect(find.byType(BillAttachedIcon), findsNWidgets(2));
    // Location and remark are separate lines.
    expect(find.text('Client lunch'), findsOneWidget);
    expect(find.text('Delhi'), findsNWidgets(3));
    expect(find.text('Add expense'), findsOneWidget);
  });

  testWidgets('readiness line filters to expenses without bill', (tester) async {
    await _pump(tester, _trip('Active'));
    await tester.tap(find.text('1 expense without bill'));
    await tester.pumpAndSettle();
    expect(find.text('Cab'), findsOneWidget);
    expect(find.text('Lunch'), findsNothing);
    expect(find.text('Without bill'), findsOneWidget);
    await tester.tap(find.byTooltip('Show all expenses'));
    await tester.pumpAndSettle();
    expect(find.text('Lunch'), findsNWidgets(2));
  });

  testWidgets('advances: own section and balance due', (tester) async {
    _advances = [
      Advance(id: 7, tripId: 1, amount: 1000, date: DateTime(2026, 12, 1), createdAt: DateTime(2026, 12, 1)),
    ];
    await _pump(tester, _trip('Active'));
    expect(find.text('Due to you'), findsOneWidget);
    expect(find.text('₹750'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Advance received'), 200);
    expect(find.text('Advance received'), findsOneWidget);
    expect(find.text('+₹1,000'), findsWidgets);
  });

  testWidgets('submitted trip: info card, Mark settled, no add button', (tester) async {
    await _pump(tester, _trip('In-process'));
    expect(find.text('Submitted on 7 Dec 2026'), findsOneWidget);
    expect(find.text('Reopen'), findsOneWidget);
    expect(find.text('Mark settled'), findsOneWidget);
    expect(find.text('Submit trip'), findsNothing);
    expect(find.text('Add expense'), findsNothing);
    expect(find.textContaining('without bill'), findsNothing);
  });

  testWidgets('export sheet warns about missing profile details', (tester) async {
    await _pump(tester, _trip('Active'));
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    expect(find.text('Export report'), findsOneWidget);
    expect(find.textContaining('Your profile is missing'), findsOneWidget);
    expect(find.text('Excel report'), findsOneWidget);
    expect(find.text('PDF report'), findsOneWidget);
    expect(find.text('1 expense has no bill and will be listed without one.'), findsOneWidget);
  });

  testWidgets('submit asks for confirmation first', (tester) async {
    await _pump(tester, _trip('Active'));
    await tester.tap(find.text('Submit trip'));
    await tester.pumpAndSettle();
    expect(find.text('Submit trip?'), findsOneWidget);
    expect(find.textContaining('1 expense has no bill.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Submit trip?'), findsNothing);
  });

  testWidgets('empty trip shows a helpful empty state', (tester) async {
    _expenses = [];
    await _pump(tester, _trip('Active'));
    expect(find.text('No expenses yet'), findsOneWidget);
    expect(find.text('Add expense'), findsNWidgets(2)); // empty state + FAB
  });

  testWidgets('large text (1.5x) does not overflow', (tester) async {
    _advances = [
      Advance(id: 7, tripId: 1, amount: 100000, date: DateTime(2026, 12, 1), createdAt: DateTime(2026, 12, 1)),
    ];
    await _pump(tester, _trip('In-process'), textScale: 1.5);
    expect(tester.takeException(), isNull);
  });

  testWidgets('swipe deletes an expense at once, with Undo', (tester) async {
    await _pump(tester, _trip('Active'));
    await tester.drag(find.text('Cab'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Cab'), findsNothing);
    expect(_expenses.map((e) => e.id), [1, 3]);
    expect(find.text('Expense deleted'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(_expenses.map((e) => e.id), [1, 2, 3]);
    expect(find.text('Cab'), findsOneWidget);
  });

  testWidgets('long-press selects; the top bar selects all and deletes with Undo', (tester) async {
    await _pump(tester, _trip('Active'));
    await tester.longPress(find.text('Cab'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.text('Add expense'), findsNothing); // FAB hidden while selecting
    await tester.tap(find.text('Lunch').first); // tap adds to the selection
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.byTooltip('Select all'));
    await tester.pumpAndSettle();
    expect(find.text('3 selected'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(_expenses, isEmpty);
    expect(find.text('3 expenses deleted'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(_expenses.length, 3);
  });

  testWidgets('back clears the selection instead of leaving', (tester) async {
    await _pump(tester, _trip('Active'));
    await tester.longPress(find.text('Cab'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Clear selection'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsNothing);
    expect(find.text('Add expense'), findsOneWidget);
  });

  testWidgets('Reorder expenses shows drag handles until Done', (tester) async {
    await _pump(tester, _trip('Active'));
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reorder expenses'));
    await tester.pumpAndSettle();
    expect(find.text('Drag to reorder'), findsOneWidget);
    expect(find.byIcon(Icons.drag_handle), findsNWidgets(3));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.drag_handle), findsNothing);
  });

  testWidgets('Add expense opens the FAB menu', (tester) async {
    await _pump(tester, _trip('Active'));
    await tester.tap(find.byTooltip('Add expense'));
    await tester.pumpAndSettle();
    expect(find.text('Scan bill'), findsOneWidget);
    expect(find.text('Upload PDF'), findsOneWidget);
    expect(find.text('Enter manually'), findsOneWidget);
    // No Gemini key: the AI items are greyed out and say why.
    expect(find.textContaining('Gemini API key'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Scan bill'), findsNothing);
  });

  testWidgets('settled trip: no swipe or selection', (tester) async {
    await _pump(tester, _trip('Settled'));
    await tester.longPress(find.text('Cab'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsNothing);
    expect(find.byType(Dismissible), findsNothing);
  });
}
