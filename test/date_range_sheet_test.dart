import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:field_expense_manager/widgets/date_range_sheet.dart';

void main() {
  Future<List<DateTimeRange?>> open(WidgetTester tester, {DateTimeRange? initial}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final results = <DateTimeRange?>[];
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            onPressed: () async => results.add(await showDateRangeSheet(
              context,
              firstDate: DateTime(2026, 12, 3),
              lastDate: DateTime(2026, 12, 20),
              initialRange: initial,
              title: 'Trip dates',
            )),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return results;
  }

  testWidgets('Save and Cancel are at the bottom, below the calendar', (tester) async {
    await open(tester, initial: DateTimeRange(start: DateTime(2026, 12, 5), end: DateTime(2026, 12, 7)));
    final saveY = tester.getCenter(find.text('Save')).dy;
    final monthY = tester.getCenter(find.text('December 2026')).dy;
    expect(saveY, greaterThan(monthY));
    expect(saveY, greaterThan(2340 / 3 * 0.8)); // bottom fifth of the screen
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.textContaining('3 days'), findsOneWidget);
  });

  testWidgets('tap start then end, Save returns the range', (tester) async {
    final results = await open(tester);
    await tester.tap(find.text('10'));
    await tester.pump();
    expect(find.textContaining('tap an end date'), findsOneWidget);
    await tester.tap(find.text('14'));
    await tester.pump();
    expect(find.textContaining('5 days'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(results.single!.start, DateTime(2026, 12, 10));
    expect(results.single!.end, DateTime(2026, 12, 14));
  });

  testWidgets('one tap + Save gives a single day; days outside range ignored', (tester) async {
    final results = await open(tester);
    await tester.tap(find.text('1').first); // 1 Dec is before firstDate
    await tester.pump();
    expect(find.text('Tap a start date'), findsOneWidget);
    await tester.tap(find.text('8'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(results.single!.start, DateTime(2026, 12, 8));
    expect(results.single!.end, DateTime(2026, 12, 8));
  });

  testWidgets('snapshot', (tester) async {
    await open(tester, initial: DateTimeRange(start: DateTime(2026, 12, 5), end: DateTime(2026, 12, 9)));
    await expectLater(
      find.byType(DateRangeSheet),
      matchesGoldenFile('../build/test_snapshots/date_range_sheet.png'),
    );
  }, skip: const bool.fromEnvironment('CI') || !const bool.fromEnvironment('SNAPSHOT'));
}
