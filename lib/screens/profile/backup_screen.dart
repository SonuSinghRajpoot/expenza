import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';

import '../../core/services/account_backup_service.dart';
import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/services/shared_storage.dart';
import '../../providers/gemini_provider.dart';
import '../../providers/user_provider.dart';
import 'settings_widgets.dart';

/// "Documents › Expenza" from "/storage/emulated/0/Documents/Expenza".
String friendlyBackupLocation(String? dir) {
  if (dir == null || dir.isEmpty) return 'phone storage';
  var d = dir.replaceAll('\\', '/');
  d = d.replaceFirst(RegExp(r'^/storage/emulated/\d+/'), '');
  d = d.replaceFirst(RegExp(r'^/sdcard/'), '');
  return d.split('/').where((s) => s.isNotEmpty).join(' › ');
}

/// One-line backup status for the Settings list.
String backupSummary(BackupStatus s) {
  if (s.isFailing) return "Couldn't save to phone storage";
  if (s.lastFileBackup == null) return 'No backup yet';
  return 'Last backup ${DateFormat('d MMM, h:mm a').format(s.lastFileBackup!)}';
}

/// Backup & restore of the profile and Gemini settings, with the real
/// status of the last backup (never claims success that didn't happen).
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  final _service = AccountBackupService();
  BackupStatus? _status;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await _service.getStatus();
    if (mounted) setState(() => _status = s);
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _backUp({bool askForAccess = false}) async {
    setState(() => _busy = true);
    if (askForAccess) await SharedStorage.canWrite(ask: true);
    final outcome = await _service.syncAccountBackup();
    await _load();
    if (mounted) setState(() => _busy = false);
    switch (outcome) {
      case BackupOutcome.savedToFile:
        _snack('Backed up to ${friendlyBackupLocation(_status?.location)}');
      case BackupOutcome.savedInAppOnly:
        _snack("Couldn't save to phone storage. Allow file access and try again.");
      case BackupOutcome.nothingToSave:
        _snack('Nothing to back up yet. Add your profile or a Gemini key first.');
    }
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    final result = await _service.manualRestore();
    if (mounted) setState(() => _busy = false);
    if (result.restored) {
      ref.invalidate(userProfileProvider);
      ref.invalidate(geminiKeysProvider);
      ref.invalidate(geminiModelProvider);
      ref.invalidate(geminiThinkingProvider);
      await _load();
      _snack(result.message ?? 'Profile and Gemini settings restored.');
    } else {
      _snack(result.message ?? 'No backup file found to restore.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    final warn = settingsWarningColor(context);
    final ok = Theme.of(context).brightness == Brightness.dark
        ? AppDesign.successDark
        : const Color(0xFF047857);

    final IconData icon;
    final Color color;
    final String title;
    final String detail;
    if (s == null) {
      icon = Icons.hourglass_empty;
      color = AppDesign.textSecondaryOf(context);
      title = 'Checking…';
      detail = '';
    } else if (s.isFailing) {
      icon = Icons.error_outline;
      color = warn;
      title = "Couldn't save to phone storage";
      detail = 'Your details are kept inside the app only, so they would be lost if '
          'Expenza is uninstalled. Allow file access so Expenza can keep a copy '
          'in Documents › Expenza.';
    } else if (s.lastFileBackup == null) {
      icon = Icons.cloud_off_outlined;
      color = AppDesign.textSecondaryOf(context);
      title = 'No backup yet';
      detail = 'Expenza backs up automatically when you change your profile or Gemini settings.';
    } else {
      icon = Icons.check_circle_outline;
      color = ok;
      title = 'Backed up';
      detail = '${DateFormat('d MMM yyyy, h:mm a').format(s.lastFileBackup!)}\n'
          'Saved to ${friendlyBackupLocation(s.location)}. Updated automatically '
          'when you change your profile or Gemini settings.';
    }

    return Scaffold(
      backgroundColor: AppDesign.surfaceOf(context),
      appBar: AppBar(
        title: const Text('Backup & restore'),
        backgroundColor: AppDesign.surfaceOf(context),
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppDesign.screenHorizontalPadding,
          8,
          AppDesign.screenHorizontalPadding,
          32,
        ),
        children: [
          OutlinedCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: color, size: 28),
                const Gap(16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppTextStyles.bodyLargeOf(context).copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                          color: s != null && s.isFailing ? warn : null,
                        ),
                      ),
                      if (detail.isNotEmpty) ...[
                        const Gap(4),
                        Text(
                          detail,
                          style: AppTextStyles.bodyMediumOf(context).copyWith(
                            color: AppDesign.textSecondaryOf(context),
                            height: 1.4,
                          ),
                        ),
                      ],
                      if (s != null && s.isFailing) ...[
                        const Gap(12),
                        FilledButton.tonal(
                          onPressed: _busy ? null : () => _backUp(askForAccess: true),
                          child: const Text('Allow access and back up'),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Gap(24),
          SettingsSection(
            title: "What's included",
            children: const [
              SettingsTile(
                icon: Icons.person_outline,
                title: 'Included',
                subtitle: 'Your profile, bank and UPI details, Gemini keys and model',
              ),
              SettingsTile(
                icon: Icons.luggage_outlined,
                title: 'Not included',
                subtitle: 'Trips, expenses and bills. These stay on this phone only. '
                    'Export trip reports (Excel and PDF) regularly to keep a copy.',
              ),
            ],
          ),
          FilledButton.icon(
            onPressed: _busy ? null : _backUp,
            icon: _busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.backup_outlined),
            label: const Text('Back up now'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          ),
          const Gap(12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _restore,
            icon: const Icon(Icons.restore_outlined),
            label: const Text('Restore from backup'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          ),
        ],
      ),
    );
  }
}
