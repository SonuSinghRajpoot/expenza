import 'dart:io';

import 'package:field_expense_manager/core/services/shared_storage.dart';
import 'package:field_expense_manager/core/services/trip_report_backup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;

  setUp(() async => tmp = await Directory.systemTemp.createTemp('shared_storage_test'));
  tearDown(() async => tmp.delete(recursive: true));

  test('writeBytes creates the folder and replaces a file it can write', () async {
    final dir = Directory('${tmp.path}/Download/Expenza');
    final a = await SharedStorage.writeBytes(dir, 'Trip_report.pdf', [1]);
    final b = await SharedStorage.writeBytes(dir, 'Trip_report.pdf', [2, 3]);
    expect(b.path, a.path);
    expect(await b.readAsBytes(), [2, 3]);
  });

  test('writeBytes saves as "name (2).ext" when the file cannot be replaced', () async {
    final dir = Directory('${tmp.path}/Docs');
    // A directory with the file's name stands in for a file left by an
    // earlier install, which Android won't let this install overwrite.
    await Directory('${dir.path}/config.json').create(recursive: true);
    final file = await SharedStorage.writeBytes(dir, 'config.json', [7]);
    expect(file.path.endsWith('config (2).json'), isTrue);
    expect(await file.readAsBytes(), [7]);
  });

  test('readableCopies lists the file and its numbered copies, newest first', () async {
    final dir = Directory(tmp.path);
    final first = File('${tmp.path}/b.json')..writeAsStringSync('1');
    final second = File('${tmp.path}/b (2).json')..writeAsStringSync('2');
    first.setLastModifiedSync(DateTime(2026, 1, 1));
    second.setLastModifiedSync(DateTime(2026, 6, 1));
    final copies = await SharedStorage.readableCopies(dir, 'b.json');
    expect(copies.map((f) => f.path.split(RegExp(r'[/\\]')).last), ['b (2).json', 'b.json']);
    expect(await SharedStorage.readableCopies(Directory('${tmp.path}/none'), 'b.json'), isEmpty);
  });

  test('canWrite needs no permission off Android or on Android 11+', () async {
    expect(await SharedStorage.canWrite(), isTrue);
    SharedStorage.debugSetFolders((sdkInt: 34, documents: '/d', downloads: '/w'));
    addTearDown(() => SharedStorage.debugSetFolders(null));
    expect(await SharedStorage.canWrite(), isTrue);
    expect((await SharedStorage.downloads('Expenza'))!.path.replaceAll('\\', '/'), '/w/Expenza');
  });

  test('report folder labels', () {
    expect(TripReportBackup.folderLabel('/storage/emulated/0/Download/Expenza/T_report.pdf'), 'Download › Expenza');
    expect(TripReportBackup.folderLabel('/storage/emulated/0/Expenza/T_report.pdf'), 'Expenza');
    expect(
      TripReportBackup.folderLabel('/storage/emulated/0/Android/data/x/files/Expenza/T_report.pdf'),
      "Expenza's own folder",
    );
  });
}
