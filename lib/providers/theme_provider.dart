import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _themePrefKey = 'user_theme_mode';

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    _loadSavedTheme();
    return ThemeMode.system;
  }

  Future<void> _loadSavedTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_themePrefKey);
    if (saved == 'light') {
      state = ThemeMode.light;
    } else if (saved == 'dark') {
      state = ThemeMode.dark;
    } else {
      state = ThemeMode.system;
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    if (mode == ThemeMode.light) {
      await prefs.setString(_themePrefKey, 'light');
    } else if (mode == ThemeMode.dark) {
      await prefs.setString(_themePrefKey, 'dark');
    } else {
      await prefs.setString(_themePrefKey, 'system');
    }
  }
}

const String _wallpaperColorsKey = 'use_wallpaper_colors';

/// Material You: take accent colours from the wallpaper (Android 12+)
/// instead of the Expenza blue. Off by default.
final wallpaperColorsProvider = NotifierProvider<WallpaperColorsNotifier, bool>(
  WallpaperColorsNotifier.new,
);

class WallpaperColorsNotifier extends Notifier<bool> {
  @override
  bool build() {
    _load();
    return false;
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool(_wallpaperColorsKey) ?? false;
    if (saved != state) state = saved;
  }

  Future<void> set(bool value) async {
    state = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_wallpaperColorsKey, value);
  }
}

/// The wallpaper's accent colour from Android 12+, or null where there is
/// none (older Android, other platforms).
final wallpaperAccentProvider = FutureProvider<Color?>((ref) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    final value = await const MethodChannel('com.fieldexpensemanager/app_update')
        .invokeMethod<int>('wallpaperAccent');
    return value == null ? null : Color(value);
  } catch (_) {
    return null;
  }
});
