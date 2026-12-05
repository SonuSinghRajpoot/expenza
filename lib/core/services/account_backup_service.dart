import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/user_profile.dart';
import '../../models/gemini_key.dart';
import '../../data/repositories/gemini_repository.dart';
import '../../data/database/database_helper.dart';

/// Manages persistent local backup and auto-restore of all Account & Gemini settings.
/// Saves to external/public storage (Documents/Expenza and Download/Expenza) so that
/// configurations survive app uninstalls and can be automatically restored on new installs.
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

  /// Checks and requests storage access for external public directories (Android).
  Future<bool> ensureStoragePermission() async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      if (await Permission.manageExternalStorage.isGranted) return true;
      final mStatus = await Permission.manageExternalStorage.request();
      if (mStatus.isGranted) return true;

      // Fallback for older Android versions
      if (await Permission.storage.isGranted) return true;
      final sStatus = await Permission.storage.request();
      return sStatus.isGranted;
    } catch (e) {
      debugPrint('AccountBackupService: permission check error: $e');
      return false;
    }
  }

  /// Candidate directory paths for persistent storage on Android and desktop platforms.
  Future<List<Directory>> _getPersistentCandidateDirs() async {
    final dirs = <Directory>[];

    if (kIsWeb) return dirs;

    if (!kIsWeb && Platform.isAndroid) {
      // 1. Primary external Documents directory (survives app uninstall)
      final docDir = Directory('/storage/emulated/0/Documents/Expenza');
      dirs.add(docDir);

      // 2. Primary external Download directory (survives app uninstall)
      final downloadDir = Directory('/storage/emulated/0/Download/Expenza');
      dirs.add(downloadDir);

      // 3. Fallback via getExternalStorageDirectory()
      try {
        final ext = await getExternalStorageDirectory();
        if (ext != null) {
          // Walk up to root /storage/emulated/0/
          final rootDoc = Directory(
            p.join(
              ext.parent.parent.parent.parent.path,
              'Documents',
              'Expenza',
            ),
          );
          dirs.add(rootDoc);
        }
      } catch (_) {}
    }

    // Standard application documents directory fallback
    try {
      final appDoc = await getApplicationDocumentsDirectory();
      dirs.add(Directory(p.join(appDoc.path, 'Expenza', 'config')));
    } catch (_) {}

    return dirs;
  }

  /// Locates the existing backup file across candidate directories.
  Future<File?> getBackupFile() async {
    if (kIsWeb) return null;

    final candidates = await _getPersistentCandidateDirs();
    for (final dir in candidates) {
      try {
        final file = File(p.join(dir.path, _configFileName));
        if (await file.exists()) {
          return file;
        }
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
          'keys': currentKeys.map((k) => k.toMap()).toList(),
        },
      };

      final jsonStr = const JsonEncoder.withIndent('  ').convert(backupData);

      // Web / SharedPreferences backup
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_spBackupKey, jsonStr);

      if (kIsWeb) return BackupOutcome.savedToFile;

      // Write to persistent external storage directories
      final candidateDirs = await _getPersistentCandidateDirs();
      String? savedDir;
      for (final dir in candidateDirs) {
        try {
          if (!await dir.exists()) {
            await dir.create(recursive: true);
          }
          final file = File(p.join(dir.path, _configFileName));
          await file.writeAsString(jsonStr, flush: true);
          // Only shared storage survives uninstalling; the app's own
          // folders don't, so they don't count as a real backup.
          final shared = dir.path.startsWith('/storage/') && !dir.path.contains('/Android/data/');
          if (shared) savedDir ??= dir.path;
        } catch (e) {
          debugPrint('AccountBackupService: failed writing to ${dir.path}: $e');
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
      if (restoredModel != null && restoredModel.isNotEmpty) {
        try {
          await GeminiRepository().setSelectedModel(restoredModel);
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
        // Automatic restores never prompt for permissions (that would open
        // Android's settings page in the middle of app start). Retry only if
        // access is already granted.
        if (!requestPermission && !kIsWeb && Platform.isAndroid) {
          final granted = await Permission.manageExternalStorage.isGranted ||
              await Permission.storage.isGranted;
          if (granted) {
            try {
              final content = await file.readAsString();
              if (content.trim().isNotEmpty) {
                return jsonDecode(content) as Map<String, dynamic>;
              }
            } catch (_) {}
          }
        }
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
