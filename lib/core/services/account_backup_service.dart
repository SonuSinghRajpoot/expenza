import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/user_profile.dart';
import '../../models/gemini_key.dart';
import '../../data/repositories/gemini_repository.dart';
import '../../data/database/database_helper.dart';
import 'shared_storage.dart';

/// Manages persistent local backup and auto-restore of all Account & Gemini settings.
/// Saves to Documents/Expenza and Download/Expenza so that the settings
/// survive uninstalling the app. After a reinstall, Android hides those
/// files from the new install, so restoring then goes through the file picker.
/// What the last backup attempt achieved.
enum BackupOutcome {
  /// Written to a file in phone storage (survives reinstalling the app).
  savedToFile,

  /// Kept only inside the app: phone storage could not be written.
  savedInAppOnly,

  /// No profile or Gemini key yet, so there was nothing to back up.
  nothingToSave,
}

/// The real state of the account backup, for the Backup screen.
class BackupStatus {
  /// When a backup last reached phone storage.
  final DateTime? lastFileBackup;

  /// Folder of that backup, e.g. "/storage/emulated/0/Documents/Expenza".
  final String? location;

  /// Set when the most recent attempt could not write to phone storage.
  final DateTime? lastFailure;

  /// False until a backup has run with outcome tracking (older versions
  /// only stored attempt times, which also counted failed attempts).
  final bool recorded;

  const BackupStatus({
    this.lastFileBackup,
    this.location,
    this.lastFailure,
    this.recorded = true,
  });

  bool get isFailing =>
      lastFailure != null &&
      (lastFileBackup == null || lastFailure!.isAfter(lastFileBackup!));
}

class AccountBackupService {
  static const String _statusOkKey = 'account_backup_last_ok';
  static const String _statusFailKey = 'account_backup_last_fail';

  /// Reads the recorded outcome of the latest backups. With no record yet
  /// (first run after updating), runs one backup to find out for real.
  Future<BackupStatus> getStatus() async {
    final status = await _readStatus();
    if (status.recorded || kIsWeb) return status;
    final outcome = await syncAccountBackup();
    if (outcome == BackupOutcome.nothingToSave) return status;
    return _readStatus();
  }

  Future<BackupStatus> _readStatus() async {
    final prefs = await SharedPreferences.getInstance();
    DateTime? okTime;
    String? location;
    final ok = prefs.getString(_statusOkKey);
    if (ok != null) {
      try {
        final map = jsonDecode(ok) as Map<String, dynamic>;
        okTime = DateTime.tryParse(map['time'] as String? ?? '');
        location = map['dir'] as String?;
      } catch (_) {}
    }
    final fail = prefs.getString(_statusFailKey);
    return BackupStatus(
      lastFileBackup: okTime,
      location: location,
      lastFailure: fail == null ? null : DateTime.tryParse(fail),
      recorded: ok != null || fail != null,
    );
  }

  static final AccountBackupService _instance =
      AccountBackupService._internal();
  factory AccountBackupService() => _instance;
  AccountBackupService._internal();

  static const String _configFileName = 'expenza_account_config.json';
  static const String _spBackupKey = 'local_account_backup_json';
  bool _isRestoring = false;

  /// Makes sure the backup can be written to phone storage. Android 11+
  /// needs no permission (an app may write to Documents and Download and
  /// read its own files there); Android 10 and older ask for the storage
  /// permission.
  Future<bool> ensureStoragePermission() => SharedStorage.canWrite(ask: true);

  /// Shared folders the backup is written to; it survives uninstalling.
  Future<List<Directory>> _sharedDirs() async {
    if (kIsWeb) return const [];
    final dirs = <Directory>[];
    final docs = await SharedStorage.documents('Expenza');
    if (docs != null) dirs.add(docs);
    final downloads = await SharedStorage.downloads('Expenza');
    if (downloads != null) dirs.add(downloads);
    return dirs;
  }

  /// The app's own copy (removed with the app).
  Future<Directory?> _appDir() async {
    if (kIsWeb) return null;
    try {
      final appDoc = await getApplicationDocumentsDirectory();
      return Directory(p.join(appDoc.path, 'Expenza', 'config'));
    } catch (_) {
      return null;
    }
  }

  /// The newest backup file this install can read. A backup made by an
  /// earlier install is hidden from this one by Android; restoring it then
  /// goes through the file picker.
  Future<File?> getBackupFile() async {
    if (kIsWeb) return null;
    File? newest;
    DateTime? newestTime;
    for (final dir in await _sharedDirs()) {
      for (final file in await SharedStorage.readableCopies(dir, _configFileName)) {
        try {
          final t = await file.lastModified();
          if (newestTime == null || t.isAfter(newestTime)) {
            newest = file;
            newestTime = t;
          }
        } catch (_) {}
      }
    }
    if (newest != null) return newest;
    final own = await _appDir();
    if (own != null) {
      final file = File(p.join(own.path, _configFileName));
      try {
        if (await file.exists()) return file;
      } catch (_) {}
    }
    return null;
  }

  /// Gets the last modified timestamp of the persistent backup.
  Future<DateTime?> getLastBackupTime() async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      final savedJson = prefs.getString(_spBackupKey);
      if (savedJson != null) {
        try {
          final map = jsonDecode(savedJson) as Map<String, dynamic>;
          final timestamp = map['last_updated'] as String?;
          if (timestamp != null) return DateTime.tryParse(timestamp);
        } catch (_) {}
      }
      return null;
    }

    final file = await getBackupFile();
    if (file != null) {
      try {
        return await file.lastModified();
      } catch (_) {}
    }

    // Fallback to SharedPreferences if file is unavailable
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedJson = prefs.getString(_spBackupKey);
      if (savedJson != null) {
        final map = jsonDecode(savedJson) as Map<String, dynamic>;
        final timestamp = map['last_updated'] as String?;
        if (timestamp != null) return DateTime.tryParse(timestamp);
      }
    } catch (_) {}

    return null;
  }

  /// Synchronizes full Account profile + Gemini settings into persistent local storage.
  Future<BackupOutcome> syncAccountBackup({
    UserProfile? profile,
    List<GeminiKey>? keys,
    String? activeModel,
  }) async {
    if (_isRestoring) return BackupOutcome.nothingToSave; // Prevent loop during restore

    try {
      // 1. Fetch current profile if not provided
      UserProfile? currentProfile = profile;
      if (currentProfile == null && !kIsWeb) {
        try {
          final db = await DatabaseHelper().database;
          final maps = await db.query('user_profile', limit: 1);
          if (maps.isNotEmpty) {
            currentProfile = UserProfile.fromMap(maps.first);
          }
        } catch (_) {}
      }

      // 2. Fetch current Gemini keys if not provided
      List<GeminiKey>? currentKeys = keys;
      if (currentKeys == null) {
        try {
          currentKeys = await GeminiRepository().getKeys();
        } catch (_) {
          currentKeys = [];
        }
      }

      // 3. Fetch active Gemini model if not provided
      String? currentModel = activeModel;
      if (currentModel == null) {
        try {
          currentModel = await GeminiRepository().getSelectedModel();
        } catch (_) {}
      }

      // Don't save empty/useless backups
      if (currentProfile == null && (currentKeys.isEmpty)) {
        return BackupOutcome.nothingToSave;
      }

      final backupData = {
        'version': 1,
        'app_name': 'Expenza',
        'last_updated': DateTime.now().toIso8601String(),
        'user_profile': currentProfile?.toMap(),
        'gemini_config': {
          'active_model': currentModel ?? GeminiRepository.defaultModel,
          'thinking_levels': await GeminiRepository().getThinkingLevels(),
          'keys': currentKeys.map((k) => k.toMap()).toList(),
        },
      };

      final jsonStr = const JsonEncoder.withIndent('  ').convert(backupData);

      // Web / SharedPreferences backup
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_spBackupKey, jsonStr);

      if (kIsWeb) return BackupOutcome.savedToFile;

      final bytes = utf8.encode(jsonStr);

      // The app's own copy, used if shared storage can't be written.
      final own = await _appDir();
      if (own != null) {
        try {
          await SharedStorage.writeBytes(own, _configFileName, bytes);
        } catch (e) {
          debugPrint('AccountBackupService: failed writing to ${own.path}: $e');
        }
      }

      // Shared storage (Documents, Download) survives uninstalling; only
      // that counts as a real backup. Background backups never ask for a
      // permission (only Android 10 and older would need one).
      String? savedDir;
      if (await SharedStorage.canWrite()) {
        for (final dir in await _sharedDirs()) {
          try {
            await SharedStorage.writeBytes(dir, _configFileName, bytes);
            savedDir ??= dir.path;
          } catch (e) {
            debugPrint('AccountBackupService: failed writing to ${dir.path}: $e');
          }
        }
      }

      // Record the real outcome so the Backup screen never claims success
      // when nothing reached phone storage.
      final now = DateTime.now().toIso8601String();
      if (savedDir != null) {
        await prefs.setString(_statusOkKey, jsonEncode({'time': now, 'dir': savedDir}));
        await prefs.remove(_statusFailKey);
        return BackupOutcome.savedToFile;
      }
      await prefs.setString(_statusFailKey, now);
      return BackupOutcome.savedInAppOnly;
    } catch (e) {
      debugPrint('AccountBackupService.syncAccountBackup error: $e');
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_statusFailKey, DateTime.now().toIso8601String());
      } catch (_) {}
      return BackupOutcome.savedInAppOnly;
    }
  }

  /// Automatically restores profile and keys if the local SQLite DB is empty.
  Future<({
    bool restored,
    UserProfile? profile,
    List<GeminiKey>? keys,
    String? activeModel,
  })> autoRestoreIfEmpty() async {
    if (_isRestoring) {
      return (restored: false, profile: null, keys: null, activeModel: null);
    }

    try {
      final backupData = await _readBackupData();
      if (backupData == null) {
        return (restored: false, profile: null, keys: null, activeModel: null);
      }

      final res = await _applyBackupData(backupData);
      return (
        restored: true,
        profile: res.profile,
        keys: res.keys,
        activeModel: res.activeModel,
      );
    } catch (e) {
      _isRestoring = false;
      debugPrint('AccountBackupService.autoRestoreIfEmpty error: $e');
      return (restored: false, profile: null, keys: null, activeModel: null);
    }
  }

  /// Manually restores account profile and Gemini keys from the persistent backup file
  /// or allows picking a backup JSON or SQLite database file via system file picker.
  Future<({
    bool restored,
    UserProfile? profile,
    List<GeminiKey>? keys,
    String? activeModel,
    String? message,
  })> manualRestore({bool allowPicker = true}) async {
    // 1. Try reading the default persistent backup file first
    final backupData = await _readBackupData(requestPermission: true);
    if (backupData != null) {
      final res = await _applyBackupData(backupData);
      return (
        restored: true,
        profile: res.profile,
        keys: res.keys,
        activeModel: res.activeModel,
        message: 'Account configuration restored successfully from Documents/Expenza!',
      );
    }

    // 2. If automatic file access is restricted by Android OS or file not found, open FilePicker
    if (allowPicker && !kIsWeb) {
      try {
        final file = await FilePicker.pickFile(
          type: FileType.any,
          dialogTitle: 'Select Expenza Backup or Database File',
        );

        if (file != null) {
          if (file.path != null) {
            return await restoreFromSpecificFile(File(file.path!));
          } else {
            final bytes = await file.readAsBytes();
            if (bytes.isNotEmpty) {
              final content = utf8.decode(bytes);
              final data = jsonDecode(content) as Map<String, dynamic>;
              final res = await _applyBackupData(data);
              return (
                restored: true,
                profile: res.profile,
                keys: res.keys,
                activeModel: res.activeModel,
                message:
                    'Account configuration restored successfully from ${file.name}!',
              );
            }
          }
        }
      } catch (e) {
        debugPrint('AccountBackupService.manualRestore picker error: $e');
      }
    }

    return (
      restored: false,
      profile: null,
      keys: null,
      activeModel: null,
      message: 'No backup file selected or found.',
    );
  }

  /// Restores from a specific file (JSON config or SQLite .db).
  Future<({
    bool restored,
    UserProfile? profile,
    List<GeminiKey>? keys,
    String? activeModel,
    String? message,
  })> restoreFromSpecificFile(File file) async {
    try {
      final fileName = p.basename(file.path).toLowerCase();

      // Case A: JSON Configuration Backup
      if (fileName.endsWith('.json') || fileName.contains('config')) {
        final content = await file.readAsString();
        final data = jsonDecode(content) as Map<String, dynamic>;
        final res = await _applyBackupData(data);
        return (
          restored: true,
          profile: res.profile,
          keys: res.keys,
          activeModel: res.activeModel,
          message: 'Account configuration restored successfully from ${p.basename(file.path)}!',
        );
      }

      // Case B: SQLite Database Backup (.db)
      if (fileName.endsWith('.db')) {
        final appDoc = await getApplicationDocumentsDirectory();
        final dbDir = Directory(p.join(appDoc.path, 'Expenza', 'db'));
        if (!await dbDir.exists()) await dbDir.create(recursive: true);
        final targetPath = p.join(dbDir.path, 'field_expenses_v1.db');

        // Copy database
        await file.copy(targetPath);

        // Re-open DB to verify and trigger auto-rekey if needed
        final db = await DatabaseHelper().database;
        await db.rawQuery('SELECT count(*) FROM sqlite_master');

        // Reload profile and keys from the newly restored database
        final profileMaps = await db.query('user_profile', limit: 1);
        final restoredProfile = profileMaps.isNotEmpty
            ? UserProfile.fromMap(profileMaps.first)
            : null;
        final restoredKeys = await GeminiRepository().getKeys();
        final restoredModel = await GeminiRepository().getSelectedModel();

        return (
          restored: true,
          profile: restoredProfile,
          keys: restoredKeys,
          activeModel: restoredModel,
          message: 'Database & all trips restored successfully from ${p.basename(file.path)}!',
        );
      }
    } catch (e) {
      debugPrint('AccountBackupService.restoreFromSpecificFile error: $e');
    }

    return (
      restored: false,
      profile: null,
      keys: null,
      activeModel: null,
      message: 'Failed to read or parse the selected backup file.',
    );
  }

  /// Internal helper to apply parsed backup data into database and repositories.
  Future<({
    UserProfile? profile,
    List<GeminiKey> keys,
    String? activeModel,
  })> _applyBackupData(Map<String, dynamic> backupData) async {
    _isRestoring = true;
    UserProfile? restoredProfile;
    List<GeminiKey> restoredKeys = [];
    String? restoredModel;

    // 1. Restore User Profile
    if (backupData['user_profile'] != null) {
      final profileMap =
          Map<String, dynamic>.from(backupData['user_profile'] as Map);
      restoredProfile = UserProfile.fromMap(profileMap);

      if (kIsWeb) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_profile', jsonEncode(profileMap));
      } else {
        try {
          final db = await DatabaseHelper().database;
          await db.delete('user_profile');
          await db.insert('user_profile', restoredProfile.toMap());
        } catch (e) {
          debugPrint('AccountBackupService: database insert profile error: $e');
        }
      }
    }

    // 2. Restore Gemini Configuration
    if (backupData['gemini_config'] != null) {
      final geminiMap =
          Map<String, dynamic>.from(backupData['gemini_config'] as Map);

      // Active Model
      restoredModel = geminiMap['active_model'] as String?;
      // Older backups record the default of their time even when it was never
      // picked; keep the current default for those.
      if (GeminiRepository.previousDefaults.contains(restoredModel)) restoredModel = null;
      if (restoredModel != null && restoredModel.isNotEmpty) {
        try {
          await GeminiRepository().setSelectedModel(restoredModel);
        } catch (_) {}
      }
      if (geminiMap['thinking_levels'] is Map) {
        try {
          await GeminiRepository()
              .saveThinkingLevels(Map<String, String>.from(geminiMap['thinking_levels'] as Map));
        } catch (_) {}
      }

      // Keys
      if (geminiMap['keys'] != null) {
        final rawKeys = geminiMap['keys'] as List;
        final geminiRepo = GeminiRepository();

        if (!kIsWeb) {
          try {
            final db = await DatabaseHelper().database;
            await db.delete('gemini_keys');
          } catch (_) {}
        }

        for (final rawKey in rawKeys) {
          final keyObj =
              GeminiKey.fromMap(Map<String, dynamic>.from(rawKey as Map));
          restoredKeys.add(keyObj);
          try {
            await geminiRepo.saveKey(keyObj);
          } catch (_) {}
        }
      }
    }

    _isRestoring = false;
    return (
      profile: restoredProfile,
      keys: restoredKeys,
      activeModel: restoredModel,
    );
  }

  /// Internal helper to read backup data from file or SharedPreferences.
  Future<Map<String, dynamic>?> _readBackupData({bool requestPermission = false}) async {
    if (requestPermission && !kIsWeb && Platform.isAndroid) {
      await ensureStoragePermission();
    }

    // 1. Check persistent file first
    final file = await getBackupFile();
    if (file != null) {
      try {
        final content = await file.readAsString();
        if (content.trim().isNotEmpty) {
          return jsonDecode(content) as Map<String, dynamic>;
        }
      } catch (e) {
        debugPrint('AccountBackupService: failed reading file: $e');
      }
    }

    // 2. Fallback to SharedPreferences
    final prefs = await SharedPreferences.getInstance();
    final savedJson = prefs.getString(_spBackupKey);
    if (savedJson != null && savedJson.trim().isNotEmpty) {
      try {
        return jsonDecode(savedJson) as Map<String, dynamic>;
      } catch (_) {}
    }

    return null;
  }
}
