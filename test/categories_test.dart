import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:field_expense_manager/core/constants/category_settings.dart';
import 'package:field_expense_manager/models/trip.dart';
import 'package:field_expense_manager/providers/trip_provider.dart';
import 'package:field_expense_manager/screens/expense_form/expense_form.dart';
import 'package:field_expense_manager/screens/profile/categories_screen.dart';
import 'package:field_expense_manager/services/gemini_service.dart';
import 'package:field_expense_manager/widgets/expense_icon.dart';

const _svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M2 2h20v20H2z"/></svg>';

class _FakeTrips extends TripListNotifier {
  @override
  Future<List<Trip>> build() async => [
    Trip(
      id: 1,
      name: 'Delhi visit',
      cities: const ['Delhi'],
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 10),
      lastModifiedAt: DateTime(2026, 12, 1),
    ),
  ];
}

Future<ProviderContainer> _pump(WidgetTester tester, Widget home, {double textScale = 1.0}) async {
  SharedPreferences.setMockInitialValues({});
  CategorySettingsNotifier.preloaded = null;
  categorySettingsListenable.value = CategorySettings.defaults;
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(overrides: [tripListProvider.overrideWith(_FakeTrips.new)]);
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: MediaQuery(
          data: MediaQueryData(size: const Size(360, 780), textScaler: TextScaler.linear(textScale)),
          child: home,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  group('CategorySettings', () {
    test('defaults: everything on, no custom icons', () {
      const s = CategorySettings.defaults;
      expect(s.enabledHeads().length, 6);
      expect(s.enabledSubHeads('Travel'), contains('Cab'));
      expect(s.svgFor('Travel', 'Cab'), isNull);
      expect(CategoriesScreen.summary(s), 'All on');
    });

    test('off categories are hidden but kept for an expense that uses them', () {
      final s = CategorySettings(
        disabledHeads: const {'Event'},
        disabledSubHeads: {CategorySettings.subKey('Travel', 'Bus')},
      );
      expect(s.enabledHeads(), isNot(contains('Event')));
      expect(s.enabledHeads(keep: 'Event'), contains('Event'));
      expect(s.enabledSubHeads('Travel'), isNot(contains('Bus')));
      expect(s.enabledSubHeads('Travel', keep: 'Bus'), contains('Bus'));
      expect(s.enabledSubHeadMap.keys, isNot(contains('Event')));
      expect(CategoriesScreen.summary(s), '2 turned off');
    });

    test('saved settings ignore unknown categories', () {
      final s = CategorySettings.fromJson({
        'disabledHeads': ['Event', 'Gone'],
        'disabledSubHeads': ['Travel::Bus', 'Travel::Spaceship'],
        'svgIcons': {'Travel::Cab': _svg, 'Nope::X': _svg, 'Food::Lunch': '  '},
      });
      expect(s.disabledHeads, {'Event'});
      expect(s.disabledSubHeads, {'Travel::Bus'});
      expect(s.svgIcons.keys, ['Travel::Cab']);
      final again = CategorySettings.fromJson(s.toJson());
      expect(again.svgFor('Travel', 'Cab'), _svg);
    });

    test('keeps at least one head and one sub-head of each head on', () async {
      SharedPreferences.setMockInitialValues({});
      CategorySettingsNotifier.preloaded = null;
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final n = c.read(categorySettingsProvider.notifier);
      for (final h in ['Travel', 'Accommodation', 'Food', 'Event', 'Miscellaneous']) {
        await n.setHeadEnabled(h, false);
      }
      expect(() => n.setHeadEnabled('Subscription', false), throwsA(isA<CategoryChangeError>()));
      await n.setSubHeadEnabled('Subscription', 'Others', false);
      expect(() => n.setSubHeadEnabled('Subscription', 'Software / App', false), throwsA(isA<CategoryChangeError>()));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(CategorySettingsNotifier.prefKey), contains('Subscription::Others'));
      await n.resetAll();
      expect(prefs.getString(CategorySettingsNotifier.prefKey), isNull);
      expect(categorySettingsListenable.value.isDefault, isTrue);
    });

    test('AI results for an off category are dropped', () {
      final r = GeminiService.normalizeResult(
        {'head': 'Travel', 'subHead': 'Bus', 'amount': 100},
        allowedHeads: const ['Travel', 'Food'],
        allowedSubHeads: const {
          'Travel': ['Cab'],
          'Food': ['Lunch'],
        },
      );
      expect(r['head'], 'Travel');
      expect(r['subHead'], isNull);
      final r2 = GeminiService.normalizeResult({'head': 'Event'}, allowedHeads: const ['Travel']);
      expect(r2['head'], isNull);
    });
  });

  test('validateSvgIcon accepts SVG and explains bad code', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(await validateSvgIcon(_svg), isNull);
    expect(await validateSvgIcon(''), contains('Paste'));
    expect(await validateSvgIcon('hello'), contains('<svg'));
    expect(await validateSvgIcon('<svg viewBox="0 0 24 24"><path d="M2 2'), isNotNull);
  });

  testWidgets('categories screen: turn off a sub-category, paste an icon', (tester) async {
    final c = await _pump(tester, const CategoriesScreen());
    expect(find.text('Categories'), findsWidgets);
    expect(find.text('All 10 sub-categories on'), findsOneWidget);

    await tester.tap(find.text('Travel'));
    await tester.pumpAndSettle();
    expect(find.byType(CategoryHeadScreen), findsOneWidget);
    expect(find.text('Use Travel'), findsOneWidget);

    // Turn Bus off.
    await tester.tap(find.bySemanticsLabel('Use Bus'));
    await tester.pumpAndSettle();
    expect(c.read(categorySettingsProvider).isSubHeadEnabled('Travel', 'Bus'), isFalse);

    // Paste an SVG for Cab.
    final cab = find.text('Cab');
    await tester.tap(cab);
    await tester.pumpAndSettle();
    expect(find.text('Icon for Cab'), findsOneWidget);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': _svg};
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.tap(find.text('Paste from clipboard'));
    await tester.pumpAndSettle();
    expect(find.byType(SvgPicture), findsWidgets); // live preview
    await tester.runAsync(() async {
      await tester.tap(find.text('Save icon'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(find.text('Icon for Cab'), findsNothing);
    expect(c.read(categorySettingsProvider).svgFor('Travel', 'Cab'), _svg);
    expect(find.text('Custom icon'), findsOneWidget);

    // Back on the list, the summary reflects both changes.
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('9 of 10 sub-categories on · 1 custom icon'), findsOneWidget);
  });

  testWidgets('bad SVG shows an error and is not saved', (tester) async {
    final c = await _pump(tester, const CategoryHeadScreen(head: 'Food'));
    await tester.tap(find.text('Lunch'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'not an svg');
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Save icon'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.textContaining("doesn't look like SVG"), findsOneWidget);
    expect(c.read(categorySettingsProvider).svgFor('Food', 'Lunch'), isNull);
  });

  testWidgets('expense form hides turned-off categories', (tester) async {
    SharedPreferences.setMockInitialValues({});
    CategorySettingsNotifier.preloaded = CategorySettings(
      disabledHeads: const {'Food'}, // the form's usual default
      disabledSubHeads: {CategorySettings.subKey('Travel', 'Bus')},
    );
    addTearDown(() => CategorySettingsNotifier.preloaded = null);
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tripListProvider.overrideWith(_FakeTrips.new)],
        child: MaterialApp(theme: ThemeData(useMaterial3: true), home: const ExpenseFormScreen(tripId: 1)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'Food'), findsNothing);
    // Starts on the first category that is on: Travel, without Bus.
    expect(find.widgetWithText(ChoiceChip, 'Cab'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Bus'), findsNothing);
  });

  testWidgets('large text (1.5x) does not overflow', (tester) async {
    await _pump(tester, const CategoriesScreen(), textScale: 1.5);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Accommodation'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Guest House'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
