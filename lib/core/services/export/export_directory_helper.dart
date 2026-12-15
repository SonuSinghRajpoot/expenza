import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../shared_storage.dart';

class ExportDirectoryHelper {
  static String normalizeLocalPath(String path) {
    if (path.isEmpty) return path;
    if (path.startsWith('file://')) {
      try {
        return Uri.parse(path).toFilePath();
      } catch (_) {
        return path;
      }
    }
    return path;
  }

  /// Returns the folder for exports, creating it if missing.
  /// - Android: Download › Expenza, which the user sees in the Files app.
  ///   Android 11+ needs no permission for it; Android 10 and older need the
  ///   storage permission, else the app's own folder is used.
  /// - iOS / others: app documents/Expenza
  static Future<Directory> getDownloadDirectory() async {
    if (Platform.isAndroid && await SharedStorage.canWrite()) {
      final shared = await SharedStorage.downloads('Expenza');
      if (shared != null) {
        try {
          await shared.create(recursive: true);
          return shared;
        } catch (e) {
          debugPrint('ExportDirectoryHelper: Download/Expenza unavailable ($e)');
        }
      }
    }
    return appDirectory();
  }

  /// The app's own export folder: always writable, but removed with the app.
  static Future<Directory> appDirectory() async {
    Directory? base;
    if (Platform.isAndroid) {
      try {
        final ext = await getExternalStorageDirectory();
        if (ext != null) base = Directory('${ext.path}/Expenza');
      } catch (_) {}
    }
    base ??= Directory('${(await getApplicationDocumentsDirectory()).path}/Expenza');
    await base.create(recursive: true);
    return base;
  }

  /// Saves a report as [fileName] in the export folder and returns its path.
  /// A same-named file is replaced; one left by an earlier install of the app
  /// can't be, so the report is saved as "name (2).ext". Falls back to the
  /// app's own folder if the shared one can't be written.
  static Future<String> saveReport(String fileName, List<int> bytes) async {
    final dir = await getDownloadDirectory();
    try {
      return (await SharedStorage.writeBytes(dir, fileName, bytes)).path;
    } catch (e) {
      debugPrint('ExportDirectoryHelper: saving to ${dir.path} failed ($e)');
      final own = await appDirectory();
      if (own.path == dir.path) rethrow;
      return (await SharedStorage.writeBytes(own, fileName, bytes)).path;
    }
  }

  /// Clean up FlutterExcel.xlsx and old duplicate files
  static Future<void> cleanupOldFiles(
      Directory directory, String correctFileName) async {
    try {
      final targetFile = File("${directory.path}/$correctFileName");
      if (await targetFile.exists()) {
        await targetFile.delete();
      }

      final flutterExcelFile = File("${directory.path}/FlutterExcel.xlsx");
      if (await flutterExcelFile.exists()) {
        await flutterExcelFile.delete();
      }

      if (await directory.exists()) {
        final files = directory.listSync();
        for (final file in files) {
          if (file is File && file.path.endsWith('.xlsx')) {
            final fileName = file.path.split('/').last;
            if (fileName == 'FlutterExcel.xlsx' ||
                fileName.startsWith('FlutterExcel') ||
                (fileName != correctFileName &&
                    fileName.contains('FlutterExcel'))) {
              try {
                await file.delete();
              } catch (_) {}
            }
          }
        }
      }
    } catch (_) {}
  }

  /// Comprehensively cleans up FlutterExcel.xlsx files from all possible locations
  static Future<void> cleanupFlutterExcelFiles() async {
    try {
      final directoriesToCheck = <Future<Directory?>>[];

      try {
        directoriesToCheck.add(getTemporaryDirectory());
      } catch (_) {}

      if (Platform.isAndroid) {
        try {
          final externalDir = await getExternalStorageDirectory();
          if (externalDir != null) {
            directoriesToCheck.add(Future.value(externalDir));
          }
        } catch (_) {}

        try {
          final downloadsDir = await getDownloadsDirectory();
          if (downloadsDir != null) {
            directoriesToCheck.add(Future.value(downloadsDir));
          }
        } catch (_) {}
      }

      try {
        final appDocDir = await getApplicationDocumentsDirectory();
        directoriesToCheck.add(Future.value(appDocDir));
      } catch (_) {}

      for (final dirFuture in directoriesToCheck) {
        try {
          final dir = await dirFuture;
          if (dir != null && await dir.exists()) {
            final flutterExcelFile = File('${dir.path}/FlutterExcel.xlsx');
            if (await flutterExcelFile.exists()) {
              await flutterExcelFile.delete();
            }
          }
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Error cleaning up FlutterExcel files: $e');
    }
  }
}
