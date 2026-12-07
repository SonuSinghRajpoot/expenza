import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:field_expense_manager/core/services/account_backup_service.dart';
import 'package:field_expense_manager/core/services/biometric_service.dart';
import 'package:field_expense_manager/models/gemini_key.dart';
import 'package:field_expense_manager/models/user_profile.dart';
import 'package:field_expense_manager/providers/gemini_provider.dart';
import 'package:field_expense_manager/providers/theme_provider.dart';
import 'package:field_expense_manager/providers/user_provider.dart';
import 'package:field_expense_manager/screens/profile/backup_screen.dart';
import 'package:field_expense_manager/screens/profile/edit_profile_page.dart';
import 'package:field_expense_manager/screens/profile/profile_details_screen.dart';
import 'package:field_expense_manager/screens/profile/profile_screen.dart';

UserProfile? _profile;
List<GeminiKey> _keys = [];

class _Profile extends UserProfileNotifier {
  @override
  Future<UserProfile?> build() async => _profile;

  @override
  Future<void> updateProfile(UserProfile profile) async {
    _profile = profile;
    state = AsyncData(profile);
  }
}

class _Keys extends GeminiKeysNotifier {
  @override
  Future<List<GeminiKey>> build() async => _keys;
}

class _Model extends GeminiModelNotifier {
  @override
  Future<String> build() async => 'gemini-3.8-flash';
}

UserProfile _full() => UserProfile(
      fullName: 'Asha Verma',
      nickName: 'Asha',
      employeeId: 'EMP042',
      email: 'asha@acme.in',
      phoneNumber: '9876543210',
      whatsappNumber: '9876543210',
      isWhatsappSameAsPhone: true,
      company: 'Acme',
      accountName: 'Asha Verma',
      accountNumber: '123456789012',
      ifscCode: 'HDFC0001234',
      bankName: 'HDFC Bank',
    );

Future<void> _pump(WidgetTester tester, Widget home, {double textScale = 1.0}) async {
  SharedPreferences.setMockInitialValues({});
  PackageInfo.setMockInitialValues(
    appName: 'Expenza',
    packageName: 'x',
    version: '1.2.5',
    buildNumber: '12',
    buildSignature: '',
  );
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      userProfileProvider.overrideWith(_Profile.new),
      geminiKeysProvider.overrideWith(_Keys.new),
      geminiModelProvider.overrideWith(_Model.new),
      appLockEnabledProvider.overrideWith((ref) => AppLockNotifier(true)),
    ],
    child: MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: MediaQuery(
        data: MediaQueryData(size: const Size(360, 780), textScaler: TextScaler.linear(textScale)),
        child: home,
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  group('report readiness', () {
    test('empty profile lists official details and payment', () {
      expect(missingReportDetails(null),
          ['Full name', 'Employee ID', 'Email', 'Company', 'Bank or UPI details']);
    });
    test('complete profile is ready', () {
      expect(missingReportDetails(_full()), isEmpty);
    });
    test('UPI alone covers payment', () {
      final p = UserProfile.fromMap({
        ..._full().toMap(),
        'account_name': null,
        'account_number': null,
        'ifsc_code': null,
        'bank_name': null,
        'upi_id': 'asha@okhdfc',
      });
      expect(missingReportDetails(p), isEmpty);
    });
    test('a started bank account lists its missing fields', () {
      final p = UserProfile.fromMap({..._full().toMap(), 'ifsc_code': ''});
      expect(missingReportDetails(p), ['IFSC']);
    });
  });

  test('account numbers are masked to the last 4 digits', () {
    expect(maskAccountNumber('123456789012'), '••••9012');
    expect(maskAccountNumber('123'), '123');
  });

  test('backup location and status are described honestly', () {
    expect(friendlyBackupLocation('/storage/emulated/0/Documents/Expenza'), 'Documents › Expenza');
    final ok = DateTime(2026, 12, 5, 10);
    expect(BackupStatus(lastFileBackup: ok).isFailing, isFalse);
    expect(BackupStatus(lastFileBackup: ok, lastFailure: ok.add(const Duration(minutes: 1))).isFailing,
        isTrue);
    expect(BackupStatus(lastFailure: ok).isFailing, isTrue);
    expect(backupSummary(BackupStatus(lastFailure: ok)), "Couldn't save to phone storage");
    expect(backupSummary(const BackupStatus()), 'No backup yet');
  });

  testWidgets('settings: profile card, groups, no Gemini key warning', (tester) async {
    _profile = null;
    _keys = [];
    await _pump(tester, const ProfileScreen());
    expect(find.text('Settings'), findsWidgets);
    expect(find.text('Set up your profile'), findsOneWidget);
    expect(find.text('5 details missing for reports'), findsOneWidget);
    expect(find.text('No API key: AI scan is off'), findsOneWidget);
    expect(find.text('System default'), findsOneWidget);
    for (final t in ['General', 'AI scanning', 'Reports', 'Data', 'About']) {
      await tester.scrollUntilVisible(find.text(t), 150);
      expect(find.text(t), findsOneWidget, reason: t);
    }
    await tester.scrollUntilVisible(find.text('Version 1.2.5 (12)'), 200);
    expect(find.text('Version 1.2.5 (12)'), findsOneWidget);
  });

  testWidgets('settings: complete profile with a key, large text has no overflow', (tester) async {
    _profile = _full();
    _keys = [GeminiKey(id: '1', label: 'Work key', apiKey: 'k', isActive: true)];
    await _pump(tester, const ProfileScreen(), textScale: 1.5);
    expect(tester.takeException(), isNull);
    expect(find.text('Asha'), findsOneWidget);
    expect(find.text('EMP042 · Acme'), findsOneWidget);
    expect(find.text('Ready for reports'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('gemini-3.8-flash · Work key'), 200);
    expect(tester.takeException(), isNull);
    expect(find.text('gemini-3.8-flash · Work key'), findsOneWidget);
  });

  testWidgets('profile page masks the account number until revealed', (tester) async {
    _profile = _full();
    await _pump(tester, const ProfileDetailsScreen());
    expect(find.text('HDFC Bank · ••••9012 · HDFC0001234'), findsOneWidget);
    expect(find.textContaining('123456789012'), findsNothing);
    await tester.tap(find.byTooltip('Show account number'));
    await tester.pumpAndSettle();
    expect(find.text('HDFC Bank · 123456789012 · HDFC0001234'), findsOneWidget);
  });

  testWidgets('profile page shows what reports are missing', (tester) async {
    _profile = UserProfile.fromMap({..._full().toMap(), 'employee_id': '', 'company': ''});
    await _pump(tester, const ProfileDetailsScreen());
    expect(find.text('Missing for reports: Employee ID, Company'), findsOneWidget);
    expect(find.text('Missing: Employee ID, Company'), findsOneWidget);
  });

  testWidgets('edit page validates and saves; asks before discarding', (tester) async {
    _profile = _full();
    await _pump(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showEditProfilePage(context, _profile, EditProfileSection.bank),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Bank account'), findsOneWidget);

    final ifsc = find.widgetWithText(TextFormField, 'IFSC code (optional)');
    await tester.enterText(ifsc, 'bad');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('IFSC is 4 letters, 0, then 6 letters or digits'), findsOneWidget);

    // Back with unsaved changes asks first.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();

    await tester.enterText(ifsc, 'icic0004321');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(_profile!.ifscCode, 'ICIC0004321');
    expect(_profile!.accountNumber, '123456789012');
  });

  testWidgets('theme dialog: radio only selects, OK applies, Cancel discards', (tester) async {
    _profile = _full();
    _keys = [];
    await _pump(tester, const ProfileScreen());
    ThemeMode mode() => ProviderScope.containerOf(tester.element(find.byType(ProfileScreen)))
        .read(themeModeProvider);

    await tester.tap(find.text('Theme'));
    await tester.pumpAndSettle();
    expect(find.text('Choose theme'), findsOneWidget);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(find.text('Choose theme'), findsOneWidget, reason: 'choosing must not close');
    expect(mode(), ThemeMode.system, reason: 'not applied before OK');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(mode(), ThemeMode.system);

    await tester.tap(find.text('Theme'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Choose theme'), findsNothing);
    expect(mode(), ThemeMode.dark);
  });
}
