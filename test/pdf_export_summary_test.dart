import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'package:field_expense_manager/core/constants/expense_constants.dart';
import 'package:field_expense_manager/core/services/export_service.dart';
import 'package:field_expense_manager/models/expense.dart';
import 'package:field_expense_manager/models/trip.dart';

class _TempPathProvider extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _TempPathProvider(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;
  @override
  Future<String?> getTemporaryPath() async => root;
  @override
  Future<String?> getDownloadsPath() async => root;
  @override
  Future<String?> getExternalStoragePath() async => root;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('summary with every head and sub-head is not cut off', () async {
    final dir = await Directory.systemTemp.createTemp('expenza_pdf_test');
    PathProviderPlatform.instance = _TempPathProvider(dir.path);

    final trip = Trip(
      id: 1,
      name: 'Many categories',
      cities: const ['Delhi'],
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 10),
      lastModifiedAt: DateTime(2026, 12, 1),
    );
    final expenses = <Expense>[];
    var i = 0;
    for (final head in ExpenseConstants.heads) {
      for (final sub in ExpenseConstants.subHeads[head]!) {
        expenses.add(Expense(
          id: ++i,
          tripId: 1,
          head: head,
          subHead: sub,
          startDate: DateTime(2026, 12, 1 + i % 9),
          endDate: DateTime(2026, 12, 1 + i % 9),
          city: 'Delhi',
          amount: 100.0 + i * 37,
          createdAt: DateTime(2026, 12, 1),
        ));
      }
    }
    expect(expenses.length, greaterThan(30));

    final path = await ExportService().exportToPdf(trip, expenses);
    expect(path, isNotNull);
    final bytes = await File(path!).readAsBytes();

    // Keep a copy to look at when the test is run with EXPENZA_PDF_OUT set.
    final out = Platform.environment['EXPENZA_PDF_OUT'];
    if (out != null) await File(out).writeAsBytes(bytes);

    // No bills attached, so every page is a summary page: with 37 rows the
    // summary must flow onto more than one page instead of being clipped.
    final pageCount = RegExp(r'/Type\s*/Page[^s]').allMatches(String.fromCharCodes(bytes)).length;
    expect(pageCount, greaterThan(1));

    await dir.delete(recursive: true);
  });
}
