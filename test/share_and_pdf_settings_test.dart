import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:field_expense_manager/core/services/app_settings.dart';
import 'package:field_expense_manager/core/services/share_intake_service.dart';
import 'package:field_expense_manager/widgets/share_sheets.dart';

void main() {
  group('SharedFile', () {
    test('reads the map sent by Android', () {
      final f = SharedFile.fromMap({
        'path': '/cache/shared/1_0_invoice.pdf',
        'mimeType': 'application/pdf',
        'name': 'invoice.pdf',
      });
      expect(f.name, 'invoice.pdf');
      expect(f.isPdf, isTrue);
      expect(f.isImage, isFalse);
    });

    test('detects PDFs by mime type even without a .pdf name', () {
      final f = SharedFile.fromMap({'path': '/cache/shared/doc', 'mimeType': 'application/pdf'});
      expect(f.isPdf, isTrue);
      expect(f.name, 'doc');
    });

    test('detects images', () {
      final f = SharedFile.fromMap({'path': '/x/bill.jpg', 'mimeType': 'image/jpeg', 'name': 'bill.jpg'});
      expect(f.isImage, isTrue);
      expect(f.isPdf, isFalse);
    });
  });

  group('AppSettings max PDF pages', () {
    test('defaults to 5', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await AppSettings.getMaxPdfPages(), 5);
    });

    test('saves and clamps to 1..50', () async {
      SharedPreferences.setMockInitialValues({});
      await AppSettings.setMaxPdfPages(12);
      expect(await AppSettings.getMaxPdfPages(), 12);
      await AppSettings.setMaxPdfPages(0);
      expect(await AppSettings.getMaxPdfPages(), 1);
      await AppSettings.setMaxPdfPages(500);
      expect(await AppSettings.getMaxPdfPages(), 50);
    });
  });

  group('Share actions sheet', () {
    Future<ShareAction?> open(WidgetTester tester, {String? aiDisabledReason}) async {
      ShareAction? picked;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  picked = await showShareActionsSheet(
                    context,
                    tripName: 'Delhi visit',
                    fileCount: 2,
                    aiDisabledReason: aiDisabledReason,
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return picked;
    }

    testWidgets('shows exactly the three options', (tester) async {
      await open(tester);
      expect(find.text('AI-Scan Receipt'), findsOneWidget);
      expect(find.text('Add to Existing Expense'), findsOneWidget);
      expect(find.text('Manual Entry'), findsOneWidget);
      expect(find.text('Add to Delhi visit'), findsOneWidget);
      expect(find.text('2 files shared'), findsOneWidget);
    });

    testWidgets('returns the chosen option', (tester) async {
      ShareAction? picked;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () async {
                picked = await showShareActionsSheet(
                  context,
                  tripName: 'T',
                  fileCount: 1,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manual Entry'));
      await tester.pumpAndSettle();
      expect(picked, ShareAction.manual);
    });

    testWidgets('trip Add Expense sheet shows only AI-Scan and Manual Entry', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => showAddExpenseSheet(context, tripName: 'Delhi visit'),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Add Expense'), findsOneWidget);
      expect(find.text('AI-Scan Receipt'), findsOneWidget);
      expect(find.text('Manual Entry'), findsOneWidget);
      expect(find.text('Add to Existing Expense'), findsNothing);
    });

    testWidgets('AI-Scan is disabled with the reason shown', (tester) async {
      await open(tester, aiDisabledReason: "You're offline");
      expect(find.text("You're offline"), findsOneWidget);
      await tester.tap(find.text('AI-Scan Receipt'));
      await tester.pumpAndSettle();
      // Sheet stays open: disabled option does nothing.
      expect(find.text('Manual Entry'), findsOneWidget);
    });
  });
}
