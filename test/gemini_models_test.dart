import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:field_expense_manager/data/repositories/gemini_repository.dart';
import 'package:field_expense_manager/models/gemini_key.dart';
import 'package:field_expense_manager/providers/gemini_provider.dart';
import 'package:field_expense_manager/screens/profile/manage_gemini_keys_dialog.dart';
import 'package:field_expense_manager/services/gemini_models.dart';

Map<String, Object?> _m(String id, {bool? thinking, String method = 'generateContent'}) => {
      'name': 'models/$id',
      'displayName': 'Name of $id',
      'description': 'About $id',
      'supportedGenerationMethods': [method, 'countTokens'],
      'thinking': ?thinking,
    };

/// Saves to memory only (no backup file or database).
class _Repo extends GeminiRepository {
  String model = 'gemini-helium';
  Map<String, String> levels = {};
  @override
  Future<String> getSelectedModel() async => model;
  @override
  Future<void> setSelectedModel(String m) async => model = m;
  @override
  Future<Map<String, String>> getThinkingLevels() async => levels;
  @override
  Future<void> setThinkingLevel(String m, String level) async => levels = {...levels, m: level};
  @override
  Future<List<GeminiKey>> getKeys() async => const [];
}

void main() {
  test('keeps models that read documents: suggested first, then newest', () {
    final models = GeminiModels.parse({
      'models': [
        _m('gemini-2.5-flash-lite'),
        _m('gemini-3.8-flash', thinking: true),
        _m('gemini-4-neon', thinking: true),
        _m('gemini-helium', thinking: true),
        _m('gemini-4-live'),
        _m('gemini-3.8-flash-tts'),
        _m('gemini-embedding-2', method: 'embedContent'),
        _m('gemini-flash-latest'),
        _m('gemini-2.5-pro'), // retired
        _m('gemma-4'),
      ],
    });
    expect(models.map((m) => m.id), ['gemini-helium', 'gemini-3.8-flash', 'gemini-4-neon', 'gemini-2.5-flash-lite']);
    expect(models.first.name, 'Name of gemini-helium');
    expect(models.first.thinks, isTrue);
  });

  test('sends the key in a header; an error reply throws', () async {
    late http.Request sent;
    final models = await GeminiModels.fetch('k', httpClient: MockClient((r) async {
      sent = r;
      return http.Response(jsonEncode({'models': [_m('gemini-helium')]}), 200);
    }));
    expect(models.single.id, 'gemini-helium');
    expect(sent.headers['x-goog-api-key'], 'k');
    expect(sent.url.toString(), isNot(contains('key=')));
    await expectLater(
      GeminiModels.fetch('bad', httpClient: MockClient((_) async => http.Response('{}', 400))),
      throwsA(isA<Exception>()),
    );
  });

  test('levels follow each model', () {
    List<String> names(String m, {bool? thinks}) => [for (final l in GeminiModels.levels(m, thinks: thinks)) l.name];
    expect(names('gemini-helium'), ['minimal', 'low', 'medium', 'high', 'xhigh']);
    expect(names('gemini-4-hydrogen'), ['low', 'medium', 'high', 'xhigh']);
    expect(names('gemini-3.8-flash'), ['low', 'medium', 'high']);
    expect(names('gemini-3.5-flash-lite'), ['minimal', 'low', 'medium', 'high']);
    expect(names('gemini-2.5-flash-lite'), isEmpty);
    expect(names('gemini-5-new'), ['low', 'medium', 'high']);
    expect(names('gemini-5-new', thinks: false), isEmpty);
    expect(GeminiModels.recommendedLevel('gemini-helium'), ThinkingLevel.low);
    expect(GeminiModels.recommendedLevel('gemini-5-new'), isNull);
  });

  testWidgets('pick a model, then its thinking level', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final repo = _Repo();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        geminiRepositoryProvider.overrideWithValue(repo),
        geminiModelListProvider.overrideWith((ref) async => (
              models: GeminiModels.parse({
                'models': [_m('gemini-helium', thinking: true), _m('gemini-3.8-flash', thinking: true), _m('gemini-4-neon')],
              }),
              live: true,
            )),
      ],
      child: const MaterialApp(home: ManageGeminiKeysDialog(initialTabIndex: 1)),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('3 models from Google'), findsOneWidget);
    expect(find.text('Name of gemini-4-neon'), findsOneWidget);

    bool selected(String label) =>
        tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label)).selected;
    expect(find.byType(ChoiceChip), findsNWidgets(5));
    expect(selected('Low (recommended)'), isTrue);
    await tester.tap(find.text('Medium'));
    await tester.pumpAndSettle();
    expect(repo.levels, {'gemini-helium': 'medium'});
    expect(selected('Medium'), isTrue);

    // Another model shows its own levels; the choice for Helium is kept.
    await tester.tap(find.text('Name of gemini-3.8-flash'));
    await tester.pumpAndSettle();
    expect(repo.model, 'gemini-3.8-flash');
    expect(find.byType(ChoiceChip), findsNWidgets(3));
    expect(selected('Medium (recommended)'), isTrue);
    expect(repo.levels, {'gemini-helium': 'medium'});
    expect(tester.takeException(), isNull);
  });
}
