import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:field_expense_manager/data/repositories/gemini_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GeminiRepository Model Configuration', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('returns default model (gemini-helium) when no model is saved', () async {
      final repo = GeminiRepository();
      final model = await repo.getSelectedModel();
      expect(model, equals(GeminiRepository.defaultModel));
      expect(model, equals('gemini-helium'));
    });

    test('preset models are the current Gemini lineup, with no retired ones', () {
      final presets = GeminiRepository.presetModels;
      expect(presets, ['gemini-helium', 'gemini-3.8-flash', 'gemini-3.5-flash-lite']);
      for (final m in presets) {
        expect(GeminiRepository.isRetired(m), isFalse, reason: m);
      }
    });

    test('can save and retrieve a preset model', () async {
      final repo = GeminiRepository();
      await repo.setSelectedModel('gemini-3.5-flash-lite');
      final model = await repo.getSelectedModel();
      expect(model, equals('gemini-3.5-flash-lite'));
    });

    test('a saved retired model is moved to the current default', () async {
      for (final retired in ['gemini-3.7-flash', 'gemini-2.5-flash', 'gemini-2.5-pro', 'gemini-4-argon']) {
        SharedPreferences.setMockInitialValues({'gemini_model_version': retired});
        final repo = GeminiRepository();
        expect(await repo.getSelectedModel(), 'gemini-helium', reason: retired);
        // and stays moved
        expect(await repo.getSelectedModel(), 'gemini-helium');
      }
    });

    test('earlier defaults move to Helium once', () async {
      for (final old in ['gemini-3.8-flash', 'gemini-4-hydrogen']) {
        SharedPreferences.setMockInitialValues({'gemini_model_version': old});
        final repo = GeminiRepository();
        expect(await repo.getSelectedModel(), 'gemini-helium', reason: old);
        // Choosing it again afterwards is kept.
        await repo.setSelectedModel(old);
        expect(await repo.getSelectedModel(), old);
      }
    });

    test('Hydrogen from the previous build moves; 3.8 Flash chosen on purpose stays', () async {
      SharedPreferences.setMockInitialValues(
          {'gemini_model_version': 'gemini-4-hydrogen', 'gemini_default_moved_to_v4': true});
      expect(await GeminiRepository().getSelectedModel(), 'gemini-helium');
      SharedPreferences.setMockInitialValues(
          {'gemini_model_version': 'gemini-3.8-flash', 'gemini_default_moved_to_v4': true});
      expect(await GeminiRepository().getSelectedModel(), 'gemini-3.8-flash');
    });

    test('can save and retrieve a custom/future model', () async {
      final repo = GeminiRepository();
      await repo.setSelectedModel('gemini-3.7-pro');
      final model = await repo.getSelectedModel();
      expect(model, equals('gemini-3.7-pro'));
    });

    test('handles whitespace trimming when saving model name', () async {
      final repo = GeminiRepository();
      await repo.setSelectedModel('   gemini-4.0-flash   ');
      final model = await repo.getSelectedModel();
      expect(model, equals('gemini-4.0-flash'));
    });

    test('falls back to default model if saved model is empty or blank', () async {
      final repo = GeminiRepository();
      await repo.setSelectedModel('   ');
      final model = await repo.getSelectedModel();
      expect(model, equals(GeminiRepository.defaultModel));
    });
  });
}
