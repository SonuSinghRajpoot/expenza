import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/repositories/gemini_repository.dart';
import 'gemini_client.dart';

/// How hard a model thinks before answering: higher is slower, and can help
/// with complicated bills.
enum ThinkingLevel {
  minimal('Minimal'),
  low('Low'),
  medium('Medium'),
  high('High'),
  xhigh('Extra high');

  const ThinkingLevel(this.label);
  final String label;

  /// The value the Gemini API expects, e.g. LOW.
  String get apiValue => name.toUpperCase();

  static ThinkingLevel? fromName(Object? name) {
    for (final l in values) {
      if (l.name == name) return l;
    }
    return null;
  }
}

/// A Gemini model that can read a bill.
class GeminiModelInfo {
  const GeminiModelInfo({required this.id, required this.name, this.description = '', this.thinks});

  /// The API name, e.g. gemini-3.8-flash.
  final String id;

  /// Google's display name, e.g. Gemini 3.8 Flash.
  final String name;
  final String description;

  /// Whether Google says the model can think; null if not known.
  final bool? thinks;

  Map<String, Object?> toMap() => {'id': id, 'name': name, 'description': description, 'thinks': thinks};

  factory GeminiModelInfo.fromMap(Map<String, dynamic> m) => GeminiModelInfo(
        id: m['id'] as String,
        name: m['name'] as String,
        description: m['description'] as String? ?? '',
        thinks: m['thinks'] as bool?,
      );
}

/// Google's live model list, and the thinking levels of each model.
///
/// The list says whether a model can think but not which levels it accepts,
/// so the levels follow Google's documentation (December 2026).
class GeminiModels {
  GeminiModels._();

  /// The generation number in a model name (3 for gemini-3.8-flash), or null
  /// for names without one, such as gemini-helium.
  static int? generation(String model) =>
      int.tryParse(RegExp(r'^gemini-(\d+)').firstMatch(model.toLowerCase())?.group(1) ?? '');

  static bool _isHelium(String id) => id.startsWith('gemini-helium');
  static bool _isFlashLite3(String id) => generation(id) == 3 && id.contains('flash-lite');

  /// The levels offered for [model]; empty when it has none to choose.
  static List<ThinkingLevel> levels(String model, {bool? thinks}) {
    final id = model.trim().toLowerCase();
    final gen = generation(id);
    if (thinks == false || (gen != null && gen < 3)) return const [];
    if (_isHelium(id)) return ThinkingLevel.values;
    if (gen == 4) return ThinkingLevel.values.sublist(1);
    if (_isFlashLite3(id)) return ThinkingLevel.values.sublist(0, 4);
    // 3.8 Flash, and the levels every newer model so far accepts.
    return const [ThinkingLevel.low, ThinkingLevel.medium, ThinkingLevel.high];
  }

  /// The level used until the user picks one, or null to leave it to the model.
  static ThinkingLevel? recommendedLevel(String model) {
    final id = model.trim().toLowerCase();
    // These default to "high", which is slow for reading a bill.
    if (_isHelium(id) || generation(id) == 4) return ThinkingLevel.low;
    // Google's own defaults.
    if (_isFlashLite3(id)) return ThinkingLevel.minimal;
    if (id == 'gemini-3.8-flash') return ThinkingLevel.medium;
    return null;
  }

  /// Models made for something other than reading a document, and moving
  /// aliases such as gemini-flash-latest.
  static final _otherPurpose = RegExp(
    r'image|tts|live|audio|embedding|transcribe|robotics|computer|omni|nano|decision|translate|research|latest',
  );

  /// Shown when Google's list has never been loaded.
  static final List<GeminiModelInfo> builtIn = [
    for (final id in GeminiRepository.presetModels) GeminiModelInfo(id: id, name: _nameFor(id)),
  ];

  static String _nameFor(String id) =>
      id.split('-').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');

  /// Asks Google which models [apiKey] can use, keeping those that can read a
  /// bill. Recommended models come first, then the newest.
  static Future<List<GeminiModelInfo>> fetch(String apiKey, {http.Client? httpClient}) async {
    final client = httpClient ?? http.Client();
    try {
      final response = await client.get(
        Uri.parse('https://generativelanguage.googleapis.com/v1beta/models?pageSize=1000'),
        headers: {'x-goog-api-key': apiKey},
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw GeminiApiException(response.statusCode, '', 'Could not load the model list');
      }
      return parse(jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>);
    } finally {
      if (httpClient == null) client.close();
    }
  }

  static List<GeminiModelInfo> parse(Map<String, dynamic> reply) {
    final byId = <String, GeminiModelInfo>{};
    for (final m in (reply['models'] as List? ?? const []).whereType<Map>()) {
      final id = '${m['name'] ?? ''}'.replaceFirst('models/', '');
      final methods = m['supportedGenerationMethods'];
      if (!id.startsWith('gemini-') ||
          methods is! List ||
          !methods.contains('generateContent') ||
          _otherPurpose.hasMatch(id) ||
          GeminiRepository.isRetired(id)) {
        continue;
      }
      byId[id] = GeminiModelInfo(
        id: id,
        name: '${m['displayName'] ?? _nameFor(id)}',
        description: '${m['description'] ?? ''}',
        thinks: m['thinking'] as bool?,
      );
    }
    // Presets first in their order; names without a number are the newest.
    int preset(String id) {
      final i = GeminiRepository.presetModels.indexOf(id);
      return i < 0 ? GeminiRepository.presetModels.length : i;
    }

    return byId.values.toList()
      ..sort((a, b) {
        final p = preset(a.id).compareTo(preset(b.id));
        if (p != 0) return p;
        final g = (generation(b.id) ?? 99).compareTo(generation(a.id) ?? 99);
        return g != 0 ? g : b.id.compareTo(a.id);
      });
  }
}
