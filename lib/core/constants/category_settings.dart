import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'expense_constants.dart';

/// This device's choices for the built-in categories: which heads and
/// sub-heads are turned off, and custom SVG icons for sub-heads.
///
/// Everything is on, with the built-in icons, until the user changes it.
/// Turning a category off only hides it when adding expenses and from
/// AI-Scan; expenses that already use it keep it.
@immutable
class CategorySettings {
  final Set<String> disabledHeads;

  /// Keys from [subKey].
  final Set<String> disabledSubHeads;

  /// SVG code per sub-head, keyed by [subKey].
  final Map<String, String> svgIcons;

  const CategorySettings({this.disabledHeads = const {}, this.disabledSubHeads = const {}, this.svgIcons = const {}});

  static const CategorySettings defaults = CategorySettings();

  /// Sub-head names can contain "/" ("Software / App"), so use a separator
  /// that never appears in a name.
  static String subKey(String head, String subHead) => '$head::$subHead';

  bool get isDefault => disabledHeads.isEmpty && disabledSubHeads.isEmpty && svgIcons.isEmpty;

  bool isHeadEnabled(String head) => !disabledHeads.contains(head);

  bool isSubHeadEnabled(String head, String subHead) => !disabledSubHeads.contains(subKey(head, subHead));

  String? svgFor(String head, String? subHead) => subHead == null ? null : svgIcons[subKey(head, subHead)];

  /// Heads to offer when adding an expense, in the usual order. [keep] stays
  /// in the list even if it is off (an expense being edited already uses it).
  List<String> enabledHeads({String? keep}) => [
    for (final h in ExpenseConstants.heads)
      if (isHeadEnabled(h) || h == keep) h,
  ];

  /// Sub-heads of [head] to offer; [keep] stays even if it is off.
  List<String> enabledSubHeads(String head, {String? keep}) => [
    for (final s in ExpenseConstants.subHeads[head] ?? const <String>[])
      if (isSubHeadEnabled(head, s) || s == keep) s,
  ];

  /// Enabled heads and their enabled sub-heads, for AI-Scan.
  Map<String, List<String>> get enabledSubHeadMap => {for (final h in enabledHeads()) h: enabledSubHeads(h)};

  int get disabledCount => disabledHeads.length + disabledSubHeads.length;

  CategorySettings copyWith({
    Set<String>? disabledHeads,
    Set<String>? disabledSubHeads,
    Map<String, String>? svgIcons,
  }) => CategorySettings(
    disabledHeads: disabledHeads ?? this.disabledHeads,
    disabledSubHeads: disabledSubHeads ?? this.disabledSubHeads,
    svgIcons: svgIcons ?? this.svgIcons,
  );

  Map<String, dynamic> toJson() => {
    'disabledHeads': disabledHeads.toList()..sort(),
    'disabledSubHeads': disabledSubHeads.toList()..sort(),
    'svgIcons': svgIcons,
  };

  /// Reads saved settings, ignoring anything that no longer matches a
  /// built-in category.
  factory CategorySettings.fromJson(Map<String, dynamic> json) {
    final heads = ExpenseConstants.heads.toSet();
    final subs = {
      for (final e in ExpenseConstants.subHeads.entries)
        for (final s in e.value) subKey(e.key, s),
    };
    Set<String> strings(dynamic v, Set<String> allowed) => {
      for (final x in (v is List ? v : const []))
        if (x is String && allowed.contains(x)) x,
    };
    final icons = <String, String>{};
    final rawIcons = json['svgIcons'];
    if (rawIcons is Map) {
      rawIcons.forEach((k, v) {
        if (k is String && v is String && subs.contains(k) && v.trim().isNotEmpty) icons[k] = v;
      });
    }
    return CategorySettings(
      disabledHeads: strings(json['disabledHeads'], heads),
      disabledSubHeads: strings(json['disabledSubHeads'], subs),
      svgIcons: icons,
    );
  }
}

/// Why a change was refused, for a snackbar.
class CategoryChangeError implements Exception {
  final String message;
  const CategoryChangeError(this.message);
  @override
  String toString() => message;
}

/// The current settings for widgets outside Riverpod (category icons are
/// drawn in sheets and lists that may not have a ProviderScope).
final ValueNotifier<CategorySettings> categorySettingsListenable = ValueNotifier(CategorySettings.defaults);

final categorySettingsProvider = NotifierProvider<CategorySettingsNotifier, CategorySettings>(
  CategorySettingsNotifier.new,
);

class CategorySettingsNotifier extends Notifier<CategorySettings> {
  static const String prefKey = 'category_settings_v1';

  /// Loaded in main() before the first frame, so icons never flicker from
  /// the built-in ones to custom ones.
  static CategorySettings? preloaded;

  /// Largest SVG accepted, in characters.
  static const int maxSvgLength = 50000;

  static Future<CategorySettings> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefKey);
      if (raw == null) return CategorySettings.defaults;
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? CategorySettings.fromJson(decoded) : CategorySettings.defaults;
    } catch (e) {
      debugPrint('CategorySettings: could not load ($e); using defaults');
      return CategorySettings.defaults;
    }
  }

  @override
  CategorySettings build() => preloaded ?? CategorySettings.defaults;

  Future<void> _save(CategorySettings next) async {
    state = next;
    categorySettingsListenable.value = next;
    final prefs = await SharedPreferences.getInstance();
    if (next.isDefault) {
      await prefs.remove(prefKey);
    } else {
      await prefs.setString(prefKey, jsonEncode(next.toJson()));
    }
  }

  /// Turns a head on or off. At least one head stays on.
  Future<void> setHeadEnabled(String head, bool enabled) {
    final s = state;
    if (!enabled && s.enabledHeads().where((h) => h != head).isEmpty) {
      throw const CategoryChangeError('Keep at least one category on.');
    }
    final next = {...s.disabledHeads};
    enabled ? next.remove(head) : next.add(head);
    return _save(s.copyWith(disabledHeads: next));
  }

  /// Turns a sub-head on or off. Each head keeps at least one sub-head on.
  Future<void> setSubHeadEnabled(String head, String subHead, bool enabled) {
    final s = state;
    if (!enabled && s.enabledSubHeads(head).where((x) => x != subHead).isEmpty) {
      throw CategoryChangeError('Keep at least one $head sub-category on.');
    }
    final next = {...s.disabledSubHeads};
    final key = CategorySettings.subKey(head, subHead);
    enabled ? next.remove(key) : next.add(key);
    return _save(s.copyWith(disabledSubHeads: next));
  }

  /// Sets a custom SVG icon, or clears it with null.
  Future<void> setSvgIcon(String head, String subHead, String? svg) {
    final next = {...state.svgIcons};
    final key = CategorySettings.subKey(head, subHead);
    final code = svg?.trim();
    if (code == null || code.isEmpty) {
      next.remove(key);
    } else {
      next[key] = code;
    }
    return _save(state.copyWith(svgIcons: next));
  }

  Future<void> resetAll() => _save(CategorySettings.defaults);
}
