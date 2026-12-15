import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/build_info.dart';
import '../../core/constants/category_settings.dart';
import '../../core/services/account_backup_service.dart';
import '../../core/services/app_settings.dart';
import '../../core/services/biometric_service.dart';
import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../../data/repositories/gemini_repository.dart';
import '../../models/user_profile.dart';
import '../../providers/gemini_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/user_provider.dart';
import '../../widgets/app_update_dialog.dart';
import 'backup_screen.dart';
import 'categories_screen.dart';
import 'manage_gemini_keys_dialog.dart';
import 'profile_details_screen.dart';
import 'settings_widgets.dart';
import '../../widgets/compact_switch.dart';

/// Settings tab: a compact profile card, then Material 3 settings groups
/// (General, AI scanning, Reports, Data, About).
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  static const _githubReleasesUrl = 'https://github.com/SonuSinghRajpoot/expenza/releases';

  bool _checkingForUpdate = false;
  int? _maxPdfPages;
  BackupStatus? _backupStatus;
  PackageInfo? _packageInfo;

  @override
  void initState() {
    super.initState();
    AppSettings.getMaxPdfPages().then((value) {
      if (mounted) setState(() => _maxPdfPages = value);
    });
    _loadBackupStatus();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _packageInfo = info);
    }).catchError((_) {});
  }

  Future<void> _loadBackupStatus() async {
    try {
      final s = await AccountBackupService().getStatus();
      if (mounted) setState(() => _backupStatus = s);
    } catch (_) {}
  }

  Future<void> _changeMaxPdfPages(int delta) async {
    final current = _maxPdfPages ?? AppSettings.defaultMaxPdfPages;
    final next = AppSettings.clampMaxPdfPages(current + delta);
    if (next == current) return;
    setState(() => _maxPdfPages = next);
    await AppSettings.setMaxPdfPages(next);
  }

  Future<void> _open(Widget page, {bool fullscreen = false}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(fullscreenDialog: fullscreen, builder: (_) => page),
    );
    // Profile edits and backups update the backup status.
    _loadBackupStatus();
  }

  Future<void> _toggleAppLock(bool enable) async {
    final success = await ref.read(appLockEnabledProvider.notifier).toggle(enable);
    if (!success && enable && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'App lock not turned on: authentication was cancelled or is not set up on this phone.',
          ),
        ),
      );
    }
  }

  static String _themeLabel(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'Light';
      case ThemeMode.dark:
        return 'Dark';
      case ThemeMode.system:
        return 'System default';
    }
  }

  Future<void> _pickTheme(ThemeMode current) async {
    // Material 3 confirmation dialog: picking a radio only selects it;
    // OK applies, Cancel (or tapping outside / Back) changes nothing.
    final picked = await showDialog<ThemeMode>(
      context: context,
      builder: (context) {
        var selected = current;
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Choose theme'),
            // Title and actions keep the 24 dp inset; the list rows span the
            // full width so the whole row is the tap target.
            contentPadding: const EdgeInsets.only(top: 16, bottom: 8),
            content: RadioGroup<ThemeMode>(
              groupValue: selected,
              onChanged: (m) {
                if (m != null) setDialogState(() => selected = m);
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final m in const [ThemeMode.system, ThemeMode.light, ThemeMode.dark])
                    RadioListTile<ThemeMode>(
                      value: m,
                      title: Text(_themeLabel(m)),
                      subtitle: m == ThemeMode.system
                          ? const Text('Follows your phone setting')
                          : null,
                      // Radio's own 12 dp padding + 12 = 24 dp, in line
                      // with the title.
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, selected),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      },
    );
    if (picked != null && picked != current) {
      ref.read(themeModeProvider.notifier).setThemeMode(picked);
    }
  }

  /// Opens this version's release notes on GitHub (all releases if the
  /// version is unknown). Says so if no browser could open it, instead of
  /// doing nothing.
  Future<void> _openReleases() async {
    final version = _packageInfo?.version;
    final uri = Uri.parse(
      version == null || version.isEmpty ? _githubReleasesUrl : '$_githubReleasesUrl/tag/v$version',
    );
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Couldn't open a browser. Release notes: github.com/SonuSinghRajpoot/expenza/releases"),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider).value;
    final themeMode = ref.watch(themeModeProvider);
    final wallpaperColors = ref.watch(wallpaperColorsProvider);
    final appLock = ref.watch(appLockEnabledProvider);
    final keyAsync = ref.watch(activeGeminiKeyProvider);
    final model = ref.watch(geminiModelProvider).value ?? GeminiRepository.defaultModel;
    final warn = settingsWarningColor(context);
    final pdfPages = _maxPdfPages ?? AppSettings.defaultMaxPdfPages;

    final key = keyAsync.value;
    final keyLoading = keyAsync.isLoading && !keyAsync.hasValue;
    final backup = _backupStatus;

    final info = _packageInfo;
    final version = info == null
        ? '—'
        : (info.buildNumber.isNotEmpty ? '${info.version} (${info.buildNumber})' : info.version);

    return Scaffold(
      backgroundColor: AppDesign.surfaceOf(context),
      body: CustomScrollView(
        slivers: [
          SliverAppBar.large(
            title: const Text(
              'Settings',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            backgroundColor: AppDesign.surfaceOf(context),
            surfaceTintColor: Colors.transparent,
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppDesign.screenHorizontalPadding,
              0,
              AppDesign.screenHorizontalPadding,
              32,
            ),
            sliver: SliverList.list(
              children: [
                _ProfileCard(
                  profile: profile,
                  onTap: () => _open(const ProfileDetailsScreen()),
                ),
                const Gap(24),
                SettingsSection(
                  title: 'General',
                  children: [
                    SettingsTile(
                      icon: themeMode == ThemeMode.dark
                          ? Icons.dark_mode_outlined
                          : themeMode == ThemeMode.light
                              ? Icons.light_mode_outlined
                              : Icons.brightness_auto_outlined,
                      title: 'Theme',
                      subtitle: _themeLabel(themeMode),
                      onTap: () => _pickTheme(themeMode),
                      showChevron: false,
                    ),
                    if (ref.watch(wallpaperAccentProvider).value != null)
                    SettingsTile(
                      icon: Icons.palette_outlined,
                      title: 'Wallpaper colours',
                      subtitle: wallpaperColors
                          ? 'Colours follow your wallpaper'
                          : 'Expenza blue',
                      onTap: () => ref.read(wallpaperColorsProvider.notifier).set(!wallpaperColors),
                      trailing: CompactSwitch(
                        value: wallpaperColors,
                        onChanged: (v) => ref.read(wallpaperColorsProvider.notifier).set(v),
                      ),
                    ),
                    SettingsTile(
                      icon: Icons.lock_outline,
                      title: 'App lock',
                      subtitle: 'Fingerprint, face or PIN to open Expenza',
                      onTap: () => _toggleAppLock(!appLock),
                      trailing: CompactSwitch(value: appLock, onChanged: _toggleAppLock),
                    ),
                  ],
                ),
                SettingsSection(
                  title: 'Expenses',
                  children: [
                    SettingsTile(
                      icon: Icons.category_outlined,
                      title: 'Categories',
                      subtitle: CategoriesScreen.summary(ref.watch(categorySettingsProvider)),
                      onTap: () => _open(const CategoriesScreen()),
                    ),
                  ],
                ),
                SettingsSection(
                  title: 'AI scanning',
                  children: [
                    SettingsTile(
                      icon: Icons.auto_awesome_outlined,
                      title: 'Gemini',
                      subtitle: keyLoading
                          ? 'Loading…'
                          : key == null
                              ? 'No API key: AI scan is off'
                              : '$model · ${key.label}',
                      subtitleColor: !keyLoading && key == null ? warn : null,
                      onTap: () => _open(const ManageGeminiKeysDialog(), fullscreen: true),
                    ),
                  ],
                ),
                SettingsSection(
                  title: 'Reports',
                  children: [
                    SettingsTile(
                      icon: Icons.picture_as_pdf_outlined,
                      title: 'Max pages per PDF',
                      subtitle: 'Larger PDFs ask before adding every page',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Fewer pages',
                            icon: const Icon(Icons.remove),
                            onPressed: pdfPages > AppSettings.minMaxPdfPages
                                ? () => _changeMaxPdfPages(-1)
                                : null,
                          ),
                          SizedBox(
                            width: 24,
                            child: Text(
                              '$pdfPages',
                              textAlign: TextAlign.center,
                              style: AppTextStyles.bodyLargeOf(context).copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'More pages',
                            icon: const Icon(Icons.add),
                            onPressed: pdfPages < AppSettings.maxMaxPdfPages
                                ? () => _changeMaxPdfPages(1)
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                SettingsSection(
                  title: 'Data',
                  children: [
                    SettingsTile(
                      icon: Icons.backup_outlined,
                      title: 'Backup & restore',
                      subtitle: backup == null ? null : backupSummary(backup),
                      subtitleColor: backup != null && backup.isFailing ? warn : null,
                      onTap: () => _open(const BackupScreen()),
                    ),
                  ],
                ),
                SettingsSection(
                  title: 'About',
                  children: [
                    SettingsTile(
                      icon: Icons.system_update_outlined,
                      title: 'Check for updates',
                      subtitle: 'Get the latest version from GitHub',
                      onTap: _checkingForUpdate
                          ? null
                          : () async {
                              setState(() => _checkingForUpdate = true);
                              await AppUpdateFlow.checkManually(context);
                              if (mounted) setState(() => _checkingForUpdate = false);
                            },
                      trailing: _checkingForUpdate
                          ? const Padding(
                              padding: EdgeInsets.only(right: 4),
                              child: SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : null,
                    ),
                    SettingsTile(
                      icon: Icons.info_outline,
                      title: 'Version $version',
                      subtitle: buildTimestamp.isNotEmpty
                          ? 'Released $buildTimestamp · release notes'
                          : 'Release notes on GitHub',
                      onTap: _openReleases,
                      trailing: Icon(
                        Icons.open_in_new,
                        size: 20,
                        color: AppDesign.textTertiaryOf(context),
                      ),
                    ),
                    SettingsTile(
                      icon: Icons.description_outlined,
                      title: 'Open-source licences',
                      onTap: () => showLicensePage(
                        context: context,
                        applicationName: 'Expenza',
                        applicationVersion: info?.version,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact profile summary: photo, name, ID · company, and what the reports
/// still need. Opens the Profile page.
class _ProfileCard extends StatelessWidget {
  final UserProfile? profile;
  final VoidCallback onTap;

  const _ProfileCard({required this.profile, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final name = profileDisplayName(profile);
    final missing = missingReportDetails(profile);
    final idLine = [profile?.employeeId, profile?.company]
        .where((s) => s != null && s.trim().isNotEmpty)
        .map((s) => s!.trim())
        .join(' · ');
    final warn = settingsWarningColor(context);
    final ok = Theme.of(context).brightness == Brightness.dark
        ? AppDesign.successDark
        : const Color(0xFF047857);

    return OutlinedCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          ProfileAvatar(profile: profile, radius: 28),
          const Gap(16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Set up your profile' : name,
                  style: AppTextStyles.bodyLargeOf(context).copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 18,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (idLine.isNotEmpty)
                  Text(
                    idLine,
                    style: AppTextStyles.bodyMediumOf(context).copyWith(
                      color: AppDesign.textSecondaryOf(context),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                const Gap(4),
                Row(
                  children: [
                    Icon(
                      missing.isEmpty ? Icons.check_circle_outline : Icons.error_outline,
                      size: 16,
                      color: missing.isEmpty ? ok : warn,
                    ),
                    const Gap(6),
                    Expanded(
                      child: Text(
                        missing.isEmpty
                            ? 'Ready for reports'
                            : missing.length == 1
                                ? '1 detail missing for reports'
                                : '${missing.length} details missing for reports',
                        style: AppTextStyles.bodyMediumOf(context).copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: missing.isEmpty ? ok : warn,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: AppDesign.textTertiaryOf(context)),
        ],
      ),
    );
  }
}
