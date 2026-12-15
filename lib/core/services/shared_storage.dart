import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';

/// Phone storage the user can see in the Files app (Documents, Download),
/// used without "All files access".
///
/// Android 11+ lets an app create files in Documents and Download and read
/// and change the ones it created, with no permission. Android 10 and older
/// need the old storage permission (declared only up to Android 10).
///
/// A file left by an earlier install of Expenza belongs to that install:
/// Android hides it from the new one, so it can be neither read nor
/// replaced. [writeBytes] then saves under the next free name
/// ("name (2).ext") instead of failing.
class SharedStorage {
  SharedStorage._();

  static const MethodChannel _channel = MethodChannel('com.fieldexpensemanager/storage');

  static ({int sdkInt, String documents, String downloads})? _folders;

  /// Overrides the folders in tests.
  @visibleForTesting
  static void debugSetFolders(({int sdkInt, String documents, String downloads})? folders) => _folders = folders;

  static Future<({int sdkInt, String documents, String downloads})?> _sharedFolders() async {
    if (_folders != null) return _folders;
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>('sharedFolders');
      if (map == null) return null;
      return _folders = (
        sdkInt: map['sdkInt'] as int,
        documents: map['documents'] as String,
        downloads: map['downloads'] as String,
      );
    } catch (e) {
      debugPrint('SharedStorage: could not read shared folders ($e)');
      return null;
    }
  }

  /// Android version (API level), or null off Android.
  static Future<int?> sdkInt() async => (await _sharedFolders())?.sdkInt;

  /// Documents › [sub], e.g. Documents/Expenza. Null off Android.
  static Future<Directory?> documents(String sub) async {
    final f = await _sharedFolders();
    return f == null ? null : Directory(p.join(f.documents, sub));
  }

  /// Download › [sub], e.g. Download/Expenza. Null off Android.
  static Future<Directory?> downloads(String sub) async {
    final f = await _sharedFolders();
    return f == null ? null : Directory(p.join(f.downloads, sub));
  }

  /// Whether files can be written to shared folders now. On Android 10 and
  /// older this needs the storage permission; with [ask] it is requested
  /// (only from a user action, never in the background).
  static Future<bool> canWrite({bool ask = false}) async {
    final sdk = await sdkInt();
    if (sdk == null || sdk >= 30) return true;
    try {
      if (await Permission.storage.isGranted) return true;
      if (!ask) return false;
      return (await Permission.storage.request()).isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Writes [bytes] to [dir]/[name], creating [dir] if needed. If that file
  /// can't be replaced (it was made by an earlier install), tries
  /// "name (2).ext", "name (3).ext" and so on. Returns the file written.
  /// Throws if nothing could be written.
  static Future<File> writeBytes(Directory dir, String name, List<int> bytes) async {
    await dir.create(recursive: true);
    final ext = p.extension(name);
    final base = p.basenameWithoutExtension(name);
    Object? lastError;
    for (var i = 1; i <= 20; i++) {
      final file = File(p.join(dir.path, i == 1 ? name : '$base ($i)$ext'));
      try {
        await file.writeAsBytes(bytes, flush: true);
        return file;
      } on FileSystemException catch (e) {
        lastError = e;
      }
    }
    throw FileSystemException('Could not save $name', dir.path, lastError is FileSystemException ? lastError.osError : null);
  }

  /// [name] and its "(n)" copies in [dir] that this install can read,
  /// newest first.
  static Future<List<File>> readableCopies(Directory dir, String name) async {
    final ext = p.extension(name);
    final base = p.basenameWithoutExtension(name);
    final found = <(File, DateTime)>[];
    for (var i = 1; i <= 20; i++) {
      final file = File(p.join(dir.path, i == 1 ? name : '$base ($i)$ext'));
      try {
        if (!await file.exists()) continue;
        // A file from an earlier install is listed but can't be opened.
        await (await file.open()).close();
        found.add((file, await file.lastModified()));
      } catch (_) {}
    }
    found.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final f in found) f.$1];
  }

  /// Opens [path] in another app (e.g. a PDF viewer). Files in shared
  /// folders open through the app's FileProvider, which needs no storage
  /// permission. Returns false if no app could open it.
  static Future<bool> open(String path, {String? mimeType}) async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final ok = await _channel.invokeMethod<bool>('openFile', {'path': path, 'mimeType': mimeType});
        if (ok == true) return true;
      } catch (e) {
        debugPrint('SharedStorage.open: $e');
      }
      // Fallback for files in the app's own folders.
    }
    final r = await OpenFilex.open(path, type: mimeType);
    return r.type == ResultType.done;
  }
}
