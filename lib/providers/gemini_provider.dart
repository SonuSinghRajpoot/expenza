import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/gemini_key.dart';
import '../data/repositories/gemini_repository.dart';
import '../services/gemini_models.dart';

final geminiRepositoryProvider = Provider((ref) => GeminiRepository());

final geminiKeysProvider =
    AsyncNotifierProvider<GeminiKeysNotifier, List<GeminiKey>>(() {
      return GeminiKeysNotifier();
    });

class GeminiKeysNotifier extends AsyncNotifier<List<GeminiKey>> {
  late final GeminiRepository _repository;

  @override
  Future<List<GeminiKey>> build() async {
    _repository = ref.watch(geminiRepositoryProvider);
    return _repository.getKeys();
  }

  Future<void> addKey(GeminiKey key) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      await _repository.saveKey(key);
      return _repository.getKeys();
    });
  }

  Future<void> updateKey(GeminiKey key) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      await _repository.saveKey(key);
      return _repository.getKeys();
    });
  }

  Future<void> deleteKey(String id) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      await _repository.deleteKey(id);
      return _repository.getKeys();
    });
  }

  Future<void> setActive(String id) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      await _repository.setActive(id);
      return _repository.getKeys();
    });
  }
}

final activeGeminiKeyProvider = Provider<AsyncValue<GeminiKey?>>((ref) {
  final keysAsync = ref.watch(geminiKeysProvider);
  return keysAsync.whenData((keys) {
    try {
      return keys.firstWhere((k) => k.isActive);
    } catch (_) {
      return null;
    }
  });
});

final geminiModelProvider =
    AsyncNotifierProvider<GeminiModelNotifier, String>(() {
      return GeminiModelNotifier();
    });

class GeminiModelNotifier extends AsyncNotifier<String> {
  late final GeminiRepository _repository;

  @override
  Future<String> build() async {
    _repository = ref.watch(geminiRepositoryProvider);
    return _repository.getSelectedModel();
  }

  Future<void> setModel(String model) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      await _repository.setSelectedModel(model);
      return _repository.getSelectedModel();
    });
  }
}

/// The thinking level picked for each model.
final geminiThinkingProvider =
    AsyncNotifierProvider<GeminiThinkingNotifier, Map<String, ThinkingLevel>>(GeminiThinkingNotifier.new);

class GeminiThinkingNotifier extends AsyncNotifier<Map<String, ThinkingLevel>> {
  @override
  Future<Map<String, ThinkingLevel>> build() async {
    final saved = await ref.watch(geminiRepositoryProvider).getThinkingLevels();
    return {
      for (final e in saved.entries) e.key: ?ThinkingLevel.fromName(e.value),
    };
  }

  Future<void> setLevel(String model, ThinkingLevel level) async {
    state = AsyncData({...?state.value, model: level});
    await ref.read(geminiRepositoryProvider).setThinkingLevel(model, level.name);
  }
}

/// The models to choose from. [live] is false when Google's list could not be
/// loaded and the last saved (or built-in) list is shown instead.
typedef GeminiModelList = ({List<GeminiModelInfo> models, bool live});

/// Loaded from Google each time the model page opens.
final geminiModelListProvider = FutureProvider.autoDispose<GeminiModelList>((ref) async {
  final repository = ref.watch(geminiRepositoryProvider);
  final keys = await ref.watch(geminiKeysProvider.future);
  final key = keys.where((k) => k.isActive).firstOrNull;
  if (key != null) {
    try {
      final models = await GeminiModels.fetch(key.apiKey);
      if (models.isNotEmpty) {
        await repository.saveModelList(jsonEncode([for (final m in models) m.toMap()]));
        return (models: models, live: true);
      }
    } catch (_) {}
  }
  try {
    final saved = jsonDecode(await repository.getSavedModelList() ?? '[]') as List;
    if (saved.isNotEmpty) {
      return (
        models: [for (final m in saved) GeminiModelInfo.fromMap(Map<String, dynamic>.from(m as Map))],
        live: false,
      );
    }
  } catch (_) {}
  return (models: GeminiModels.builtIn, live: false);
});
