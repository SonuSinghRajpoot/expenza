import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'expense_constants.dart';

/// A category the user added, with the colour they picked (ARGB).
@immutable
class CustomHead {
  final String name;
  final int color;

  const CustomHead(this.name, this.color);

  Map<String, dynamic> toJson() => {'name': name, 'color': color};

  @override
  bool operator ==(Object other) => other is CustomHead && other.name == name && other.color == color;

  @override
  int get hashCode => Object.hash(name, color);
}

/// This device's categories: the built-in heads and sub-heads plus any the
/// user added, which ones are turned off, and custom SVG icons.
///
/// Everything built in is on, with the built-in icons, until the user
/// changes it. Turning a category off (or deleting one the user added) only
/// hides it when adding expenses and from AI-Scan; expenses that already use
/// it keep it.
@immutable
class CategorySettings {
  final Set<String> disabledHeads;

  /// Keys from [subKey].
  final Set<String> disabledSubHeads;

  /// SVG code keyed by [subKey] for a sub-head, or [headKey] for a head.
  final Map<String, String> svgIcons;

  /// Heads the user added, after the built-in ones.
  final List<CustomHead> customHeads;

  /// Sub-heads the user added, per head (built-in or custom), after any
  /// built-in sub-heads.
  final Map<String, List<String>> customSubHeads;

  const CategorySettings({
    this.disabledHeads = const {},
    this.disabledSubHeads = const {},
    this.svgIcons = const {},
    this.customHeads = const [],
    this.customSubHeads = const {},
  });

  static const CategorySettings defaults = CategorySettings();

  /// Longest name for a category or sub-category.
  static const int maxNameLength = 30;

  /// Sub-head names can contain "/" ("Software / App"), so use a separator
  /// that never appears in a name.
  static String subKey(String head, String subHead) => '$head::$subHead';

  /// Key for a head's own icon.
  static String headKey(String head) => '$head::';

  bool get isDefault =>
      disabledHeads.isEmpty &&
      disabledSubHeads.isEmpty &&
      svgIcons.isEmpty &&
      customHeads.isEmpty &&
      customSubHeads.values.every((l) => l.isEmpty);

  /// Built-in heads, then the user's.
  List<String> get allHeads => [...ExpenseConstants.heads, for (final c in customHeads) c.name];

  bool isCustomHead(String head) => customHeads.any((c) => c.name == head);

  bool isCustomSubHead(String head, String subHead) => customSubHeads[head]?.contains(subHead) ?? false;

  /// The colour picked for a custom head, or null for built-in ones.
  int? customHeadColor(String head) => customHeads.where((c) => c.name == head).firstOrNull?.color;

  /// Every sub-head of [head]: built-in, then the user's, with the built-in
  /// "Others" kept last.
  List<String> subHeadsOf(String head) {
    final builtIn = ExpenseConstants.subHeads[head] ?? const <String>[];
    final hasOthers = builtIn.isNotEmpty && builtIn.last == 'Others';
    return [
      ...hasOthers ? builtIn.sublist(0, builtIn.length - 1) : builtIn,
      ...?customSubHeads[head],
      if (hasOthers) 'Others',
    ];
  }

  bool isHeadEnabled(String head) => !disabledHeads.contains(head);

  bool isSubHeadEnabled(String head, String subHead) => !disabledSubHeads.contains(subKey(head, subHead));

  /// Custom SVG for a sub-head, or for the head itself when [subHead] is null.
  String? svgFor(String head, String? subHead) => svgIcons[subHead == null ? headKey(head) : subKey(head, subHead)];

  /// Heads to offer when adding an expense, in the usual order. [keep] stays
  /// in the list even if it is off (an expense being edited already uses it).
  List<String> enabledHeads({String? keep}) => [
    for (final h in allHeads)
      if (isHeadEnabled(h) || h == keep) h,
  ];

  /// Sub-heads of [head] to offer; [keep] stays even if it is off.
  List<String> enabledSubHeads(String head, {String? keep}) => [
    for (final s in subHeadsOf(head))
      if (isSubHeadEnabled(head, s) || s == keep) s,
  ];

  /// Enabled heads and their enabled sub-heads, for AI-Scan.
  Map<String, List<String>> get enabledSubHeadMap => {for (final h in enabledHeads()) h: enabledSubHeads(h)};

  int get disabledCount => disabledHeads.length + disabledSubHeads.length;

  int get addedCount => customHeads.length + customSubHeads.values.fold(0, (n, l) => n + l.length);

  CategorySettings copyWith({
    Set<String>? disabledHeads,
    Set<String>? disabledSubHeads,
    Map<String, String>? svgIcons,
    List<CustomHead>? customHeads,
    Map<String, List<String>>? customSubHeads,
  }) => CategorySettings(
    disabledHeads: disabledHeads ?? this.disabledHeads,
    disabledSubHeads: disabledSubHeads ?? this.disabledSubHeads,
    svgIcons: svgIcons ?? this.svgIcons,
    customHeads: customHeads ?? this.customHeads,
    customSubHeads: customSubHeads ?? this.customSubHeads,
  );

  Map<String, dynamic> toJson() => {
    'disabledHeads': disabledHeads.toList()..sort(),
    'disabledSubHeads': disabledSubHeads.toList()..sort(),
    'svgIcons': svgIcons,
    'customHeads': [for (final c in customHeads) c.toJson()],
    'customSubHeads': {
      for (final e in customSubHeads.entries)
        if (e.value.isNotEmpty) e.key: e.value,
    },
  };

  /// Reads saved settings, ignoring anything that no longer matches a
  /// category.
  factory CategorySettings.fromJson(Map<String, dynamic> json) {
    final custom = <CustomHead>[];
    final rawHeads = json['customHeads'];
    if (rawHeads is List) {
      for (final h in rawHeads) {
        if (h is! Map) continue;
        final name = h['name'];
        final color = h['color'];
        if (name is! String || nameError(name) != null) continue;
        final taken = [...ExpenseConstants.heads, ...custom.map((c) => c.name)];
        if (taken.any((t) => t.toLowerCase() == name.trim().toLowerCase())) continue;
        custom.add(CustomHead(name.trim(), color is int ? color : 0xFF64748B));
      }
    }
    final heads = {...ExpenseConstants.heads, for (final c in custom) c.name};

    final customSubs = <String, List<String>>{};
    final rawSubs = json['customSubHeads'];
    if (rawSubs is Map) {
      rawSubs.forEach((head, list) {
        if (head is! String || !heads.contains(head) || list is! List) return;
        final out = <String>[];
        for (final s in list) {
          if (s is! String || nameError(s) != null) continue;
          final taken = [...?ExpenseConstants.subHeads[head], ...out];
          if (taken.any((t) => t.toLowerCase() == s.trim().toLowerCase())) continue;
          out.add(s.trim());
        }
        if (out.isNotEmpty) customSubs[head] = out;
      });
    }

    final subs = {
      for (final h in heads)
        for (final s in [...?ExpenseConstants.subHeads[h], ...?customSubs[h]]) subKey(h, s),
    };
    final iconKeys = {...subs, for (final h in heads) headKey(h)};
    Set<String> strings(dynamic v, Set<String> allowed) => {
      for (final x in (v is List ? v : const []))
        if (x is String && allowed.contains(x)) x,
    };
    final icons = <String, String>{};
    final rawIcons = json['svgIcons'];
    if (rawIcons is Map) {
      rawIcons.forEach((k, v) {
        if (k is String && v is String && iconKeys.contains(k) && v.trim().isNotEmpty) icons[k] = v;
      });
    }
    return CategorySettings(
      disabledHeads: strings(json['disabledHeads'], heads),
      disabledSubHeads: strings(json['disabledSubHeads'], subs),
      svgIcons: icons,
      customHeads: custom,
      customSubHeads: customSubs,
    );
  }

  /// Why [name] can't be used as a category or sub-category name, or null.
  static String? nameError(String name) {
    final t = name.trim();
    if (t.isEmpty) return 'Enter a name.';
    if (t.length > maxNameLength) return 'Use $maxNameLength characters or fewer.';
    if (t.contains('::')) return 'A name can’t contain "::".';
    return null;
  }

  /// Why a new head called [name] can't be added, or null.
  String? newHeadError(String name) {
    final e = nameError(name);
    if (e != null) return e;
    final t = name.trim().toLowerCase();
    if (allHeads.any((h) => h.toLowerCase() == t)) return 'There’s already a category with this name.';
    return null;
  }

  /// Why a new sub-head of [head] called [name] can't be added, or null.
  String? newSubHeadError(String head, String name) {
    final e = nameError(name);
    if (e != null) return e;
    final t = name.trim().toLowerCase();
    if (subHeadsOf(head).any((s) => s.toLowerCase() == t)) return '$head already has a sub-category with this name.';
    return null;
  }
}

/// Why a change was refused, for a snackbar.
class CategoryChangeError implements Exception {
  final String message;
  const CategoryChangeError(this.message);
  @override
  String toString() => message;
}

/// The current settings for widgets outside Riverpod (category icons and
/// colours are drawn in sheets and lists that may not have a ProviderScope).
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

  /// Sets a custom SVG icon for a sub-head, or for the head when [subHead]
  /// is null. Null or empty [svg] goes back to the built-in icon.
  Future<void> setSvgIcon(String head, String? subHead, String? svg) {
    final next = {...state.svgIcons};
    final key = subHead == null ? CategorySettings.headKey(head) : CategorySettings.subKey(head, subHead);
    final code = svg?.trim();
    if (code == null || code.isEmpty) {
      next.remove(key);
    } else {
      next[key] = code;
    }
    return _save(state.copyWith(svgIcons: next));
  }

  /// Adds a category after the existing ones. Returns its name as saved.
  Future<String> addHead(String name, int color) async {
    final error = state.newHeadError(name);
    if (error != null) throw CategoryChangeError(error);
    final head = name.trim();
    await _save(state.copyWith(customHeads: [...state.customHeads, CustomHead(head, color)]));
    return head;
  }

  /// Adds a sub-category to [head]. Returns its name as saved.
  Future<String> addSubHead(String head, String name) async {
    final error = state.newSubHeadError(head, name);
    if (error != null) throw CategoryChangeError(error);
    final sub = name.trim();
    final next = {...state.customSubHeads};
    next[head] = [...?next[head], sub];
    await _save(state.copyWith(customSubHeads: next));
    return sub;
  }

  /// Deletes a category the user added, with its sub-categories and icons.
  /// Expenses that use it keep the name.
  Future<void> deleteHead(String head) {
    final s = state;
    if (!s.isCustomHead(head)) throw const CategoryChangeError('Built-in categories can be turned off, not deleted.');
    if (s.isHeadEnabled(head) && s.enabledHeads().where((h) => h != head).isEmpty) {
      throw const CategoryChangeError('Keep at least one category on.');
    }
    final prefix = CategorySettings.headKey(head);
    return _save(
      s.copyWith(
        customHeads: [...s.customHeads.where((c) => c.name != head)],
        customSubHeads: {...s.customSubHeads}..remove(head),
        disabledHeads: {...s.disabledHeads}..remove(head),
        disabledSubHeads: {...s.disabledSubHeads.where((k) => !k.startsWith(prefix))},
        svgIcons: {...s.svgIcons}..removeWhere((k, _) => k.startsWith(prefix)),
      ),
    );
  }

  /// Deletes a sub-category the user added. Expenses that use it keep the
  /// name.
  Future<void> deleteSubHead(String head, String subHead) {
    final s = state;
    if (!s.isCustomSubHead(head, subHead)) {
      throw const CategoryChangeError('Built-in sub-categories can be turned off, not deleted.');
    }
    final key = CategorySettings.subKey(head, subHead);
    if (s.isSubHeadEnabled(head, subHead) &&
        s.subHeadsOf(head).length > 1 &&
        s.enabledSubHeads(head).where((x) => x != subHead).isEmpty) {
      throw CategoryChangeError('Keep at least one $head sub-category on.');
    }
    final subs = {...s.customSubHeads};
    subs[head] = [...?subs[head]]..remove(subHead);
    if (subs[head]!.isEmpty) subs.remove(head);
    return _save(
      s.copyWith(
        customSubHeads: subs,
        disabledSubHeads: {...s.disabledSubHeads}..remove(key),
        svgIcons: {...s.svgIcons}..remove(key),
      ),
    );
  }

  Future<void> resetAll() => _save(CategorySettings.defaults);
}
