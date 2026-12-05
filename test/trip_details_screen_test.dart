import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:field_expense_manager/models/advance.dart';
import 'package:field_expense_manager/models/expense.dart';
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
    expect(find.byType(BillAttachedChip), findsNWidgets(2));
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
}
