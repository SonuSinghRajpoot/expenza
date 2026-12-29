import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:field_expense_manager/screens/expense_form/ai_scan_screen.dart';
import 'package:field_expense_manager/services/gemini_service.dart';

Future<void> _pump(WidgetTester tester, AiScanScreen screen) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => screen)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400)); // route fade-in
}

void main() {
  testWidgets('steps advance with real stages; failure offers manual entry', (tester) async {
    final answer = Completer<Map<String, dynamic>?>();
    await _pump(
      tester,
      AiScanScreen(
        tripId: 1,
        paths: const ['bill.jpg'],
        prepareForTest: () async => ['/bills/a.jpg', '/bills/b.jpg'],
        analyzeForTest: (onStage) {
          onStage(AiScanStage.askingGemini);
          return answer.future;
        },
      ),
    );
    await tester.pump(const Duration(milliseconds: 300)); // start delay
    await tester.pump(const Duration(milliseconds: 600)); // prepare (paced)
    await tester.pump(const Duration(milliseconds: 400)); // animations
    expect(find.text('2 pages ready'), findsOneWidget);
    expect(find.text('2 pages'), findsOneWidget);
    expect(find.text('Reading the text on your phone'), findsNothing);
    expect(find.text('Reading amount, date, city and category in one go'), findsOneWidget);
    expect(find.text('Fill in manually instead'), findsOneWidget);

    // The line stays put (one request), with a note if it takes a while.
    await tester.pump(const Duration(milliseconds: 1900));
    expect(find.text('Reading amount, date, city and category in one go'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Still working'), findsOneWidget);

    answer.complete(null);
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pumpAndSettle();
    expect(find.textContaining("Gemini couldn't read this bill"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Fill in manually'), findsOneWidget);
  });

  testWidgets('success shows a summary and the done check', (tester) async {
    final answer = Completer<Map<String, dynamic>?>();
    await _pump(
      tester,
      AiScanScreen(
        tripId: 1,
        paths: const ['bill.jpg'],
        prepareForTest: () async => ['/bills/a.jpg'],
        analyzeForTest: (onStage) {
          onStage(AiScanStage.preparing);
          onStage(AiScanStage.askingGemini);
          return answer.future;
        },
      ),
    );
    // Done as soon as the answer is in; the hand-over is 200 ms later.
    answer.complete({'amount': 1250, 'head': 'Food', 'subHead': 'Lunch', 'date': '2026-12-02'});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('1 picture ready'), findsOneWidget);
    expect(find.text('Read with Gemini'), findsOneWidget);
    expect(find.textContaining('₹1,250'), findsOneWidget);
    // Close before the hand-over to the form; the pending hand-over is dropped.
    await tester.tap(find.byTooltip('Close'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('a failed scan shows the real reason', (tester) async {
    await _pump(
      tester,
      AiScanScreen(
        tripId: 1,
        paths: const ['bill.jpg'],
        prepareForTest: () async => ['/bills/a.jpg'],
        analyzeForTest: (_) async => throw GeminiScanException("You've reached Gemini's usage limit."),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text("You've reached Gemini's usage limit."), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Fill in manually'), findsOneWidget);
  });

  testWidgets('cancelling at the PDF limit closes the screen', (tester) async {
    await _pump(
      tester,
      AiScanScreen(
        tripId: 1,
        paths: const ['big.pdf'],
        prepareForTest: () async => null,
        analyzeForTest: (_) async => null,
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });
}
