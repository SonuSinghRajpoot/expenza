import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/database_helper.dart';
import '../../models/gemini_key.dart';
import '../../core/services/account_backup_service.dart';

class GeminiRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  static const String _keysKey = 'gemini_keys';
  static const String _modelKey = 'gemini_model_version';

  /// Gemini models offered in Profile → Gemini AI (Google's current lineup,
  /// December 2026). Any other model name can still be entered by hand.
  /// Gemini Helium: Google's fast general-purpose model (successor to Gemini 4
  /// Hydrogen), available on the free tier.
  static const String defaultModel = 'gemini-helium';
  static const List<String> presetModels = [
    'gemini-helium',
    'gemini-3.8-flash',
    'gemini-3.5-flash-lite',
  ];

  /// Earlier defaults. A saved choice of one is moved to [defaultModel] once,
  /// since most people never picked it themselves.
  static const Set<String> previousDefaults = {'gemini-3.8-flash', 'gemini-4-hydrogen'};
  static const String _movedToHeliumKey = 'gemini_default_moved_to_helium';

  /// Set by an earlier version when 3.8 Flash was chosen on purpose.
  static const String _movedToV4Key = 'gemini_default_moved_to_v4';

  /// Models Google has retired or redirects to a newer one. A saved choice of
  /// one of these is moved to [defaultModel] automatically.
  static const Set<String> retiredModels = {
    'gemini-4-argon',
    'gemini-3.7-flash',
    'gemini-2.5-flash',
    'gemini-2.5-pro',
    'gemini-2.0-flash',
    'gemini-1.5-flash',
    'gemini-1.5-pro',
  };

  static bool isRetired(String model) =>
      retiredModels.contains(model.trim().toLowerCase());

  Future<String> getSelectedModel() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_modelKey);
    if (saved != null && saved.trim().isNotEmpty) {
      final chose38 = saved.trim() == 'gemini-3.8-flash' && (prefs.getBool(_movedToV4Key) ?? false);
      if (previousDefaults.contains(saved.trim()) &&
          !chose38 &&
          !(prefs.getBool(_movedToHeliumKey) ?? false)) {
        await prefs.setBool(_movedToHeliumKey, true);
        await prefs.setString(_modelKey, defaultModel);
        return defaultModel;
      }
      if (isRetired(saved)) {
        // Move users off a retired model so AI-Scan keeps working.
        await prefs.setString(_modelKey, defaultModel);
        return defaultModel;
      }
      return saved.trim();
    }
    return defaultModel;
  }

  Future<void> setSelectedModel(String model) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_movedToHeliumKey, true); // an explicit choice is kept
    await prefs.setString(_modelKey, model.trim());
    await AccountBackupService().syncAccountBackup(activeModel: model.trim());
  }

  static const String _thinkingKey = 'gemini_thinking_levels';
  static const String _modelListKey = 'gemini_model_list';

  /// The thinking level the user picked for each model, by level name.
  /// Models without an entry use the recommended level.
  Future<Map<String, String>> getThinkingLevels() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      return Map<String, String>.from(jsonDecode(prefs.getString(_thinkingKey) ?? '{}') as Map);
    } catch (_) {
      return {};
    }
  }

  /// Replaces all saved levels (used when restoring a backup).
  Future<void> saveThinkingLevels(Map<String, String> levels) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_thinkingKey, jsonEncode(levels));
  }

  Future<void> setThinkingLevel(String model, String level) async {
    await saveThinkingLevels({...await getThinkingLevels(), model.trim(): level});
    await AccountBackupService().syncAccountBackup();
  }

  /// The last model list loaded from Google (JSON), for use without internet.
  Future<String?> getSavedModelList() async => (await SharedPreferences.getInstance()).getString(_modelListKey);

  Future<void> saveModelList(String json) async =>
      (await SharedPreferences.getInstance()).setString(_modelListKey, json);

  Future<List<GeminiKey>> getKeys() async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      final String? keysJson = prefs.getString(_keysKey);
      if (keysJson != null) {
        final List<dynamic> decoded = jsonDecode(keysJson);
        return decoded.map((item) => GeminiKey.fromMap(item)).toList();
      }

      // Check persistent backup on fresh web session
      final restored = await AccountBackupService().autoRestoreIfEmpty();
      return restored.keys ?? [];
    }

    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query('gemini_keys');
    if (maps.isNotEmpty) {
      return maps.map((item) => GeminiKey.fromMap(item)).toList();
    }

    // SQLite table is empty (e.g. fresh install). Attempt auto-restore from persistent backup!
    final restored = await AccountBackupService().autoRestoreIfEmpty();
    return restored.keys ?? [];
  }

  Future<void> saveKey(GeminiKey key) async {
    if (kIsWeb) {
      final keys = await getKeys();
      final index = keys.indexWhere((k) => k.id == key.id);

      // If setting this one to active, deactivate others
      if (key.isActive) {
        for (var i = 0; i < keys.length; i++) {
          keys[i] = keys[i].copyWith(isActive: false);
        }
      }

      if (index >= 0) {
        keys[index] = key;
      } else {
        keys.add(key);
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _keysKey,
        jsonEncode(keys.map((k) => k.toMap()).toList()),
      );
      await AccountBackupService().syncAccountBackup(keys: keys);
      return;
    }

    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      if (key.isActive) {
        await txn.update('gemini_keys', {'is_active': 0});
      }

      final existing = await txn.query(
        'gemini_keys',
        where: 'id = ?',
        whereArgs: [key.id],
      );

      if (existing.isEmpty) {
        await txn.insert('gemini_keys', key.toMap());
      } else {
        await txn.update(
          'gemini_keys',
          key.toMap(),
          where: 'id = ?',
          whereArgs: [key.id],
        );
      }
    });

    final updatedKeys = await getKeys();
    await AccountBackupService().syncAccountBackup(keys: updatedKeys);
  }

  Future<void> deleteKey(String id) async {
    if (kIsWeb) {
      final keys = await getKeys();
      keys.removeWhere((k) => k.id == id);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _keysKey,
        jsonEncode(keys.map((k) => k.toMap()).toList()),
      );
      await AccountBackupService().syncAccountBackup(keys: keys);
      return;
    }

    final db = await _dbHelper.database;
    await db.delete('gemini_keys', where: 'id = ?', whereArgs: [id]);
    final updatedKeys = await getKeys();
    await AccountBackupService().syncAccountBackup(keys: updatedKeys);
  }

  Future<void> setActive(String id) async {
    if (kIsWeb) {
      final keys = await getKeys();
      for (var i = 0; i < keys.length; i++) {
        keys[i] = keys[i].copyWith(isActive: keys[i].id == id);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _keysKey,
        jsonEncode(keys.map((k) => k.toMap()).toList()),
      );
      await AccountBackupService().syncAccountBackup(keys: keys);
      return;
    }

    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await txn.update('gemini_keys', {'is_active': 0});
      await txn.update(
        'gemini_keys',
        {'is_active': 1},
        where: 'id = ?',
        whereArgs: [id],
      );
    });

    final updatedKeys = await getKeys();
    await AccountBackupService().syncAccountBackup(keys: updatedKeys);
  }
}
