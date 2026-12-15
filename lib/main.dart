import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'core/services/biometric_service.dart';
import 'core/services/export_notification_service.dart';
import 'core/theme/app_theme.dart';
import 'providers/theme_provider.dart';
import 'screens/main_navigation_screen.dart';
import 'core/constants/category_settings.dart';
import 'widgets/biometric_lock_gate.dart';
import 'widgets/sharing_listener.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Pick bill photos with Android's Photo Picker: no storage permission,
  // and the user chooses exactly which photos Expenza sees.
  final picker = ImagePickerPlatform.instance;
  if (picker is ImagePickerAndroid) picker.useAndroidPhotoPicker = true;

  // Google Sans Flex ships inside the app (assets/fonts); show its licence.
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString(
      'assets/fonts/OFL-GoogleSansFlex.txt',
    );
    yield LicenseEntryWithLineBreaks(['Google Sans Flex'], license);
  });

  // Modern Android Edge-to-Edge System UI mode
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  await ExportNotificationService().initialize();
  final isLockEnabled = await BiometricService.isAppLockEnabled();
  CategorySettingsNotifier.preloaded = await CategorySettingsNotifier.load();
  categorySettingsListenable.value = CategorySettingsNotifier.preloaded!;

  runApp(
    ProviderScope(
      overrides: [
        appLockEnabledProvider.overrideWith(
          (ref) => AppLockNotifier(isLockEnabled),
        ),
      ],
      child: const FieldExpenseApp(),
    ),
  );
}

class FieldExpenseApp extends ConsumerWidget {
  const FieldExpenseApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final useWallpaper = ref.watch(wallpaperColorsProvider);

    final accent = useWallpaper
        ? ref.watch(wallpaperAccentProvider).value
        : null;
    final lightDynamic = accent == null
        ? null
        : ColorScheme.fromSeed(seedColor: accent);
    final darkDynamic = accent == null
        ? null
        : ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.dark);

    return MaterialApp(
      title: 'Expenza',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(useWallpaper ? lightDynamic : null),
      darkTheme: AppTheme.dark(useWallpaper ? darkDynamic : null),
      themeMode: themeMode,
      builder: (context, child) {
        final brightness = Theme.of(context).brightness;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: AppTheme.getSystemUiOverlayStyle(brightness),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const SharingListener(
        child: BiometricLockGate(child: MainNavigationScreen()),
      ),
    );
  }
}
