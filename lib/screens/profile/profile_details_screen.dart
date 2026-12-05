import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../../models/user_profile.dart';
import '../../providers/user_provider.dart';
import 'edit_profile_page.dart';
import 'settings_widgets.dart';

/// Details the Excel/PDF reports print that are still empty. Payment needs
/// either a complete bank account or a UPI ID.
List<String> missingReportDetails(UserProfile? p) {
  bool empty(String? v) => v == null || v.trim().isEmpty;
  final missing = <String>[
    if (empty(p?.fullName)) 'Full name',
    if (empty(p?.employeeId)) 'Employee ID',
    if (empty(p?.email)) 'Email',
    if (empty(p?.company)) 'Company',
  ];
  final bank = {
    'Account holder': p?.accountName,
    'Account number': p?.accountNumber,
    'IFSC': p?.ifscCode,
    'Bank name': p?.bankName,
  };
  final bankStarted = bank.values.any((v) => !empty(v));
  if (bankStarted) {
    missing.addAll(bank.entries.where((e) => empty(e.value)).map((e) => e.key));
  } else if (empty(p?.upiId)) {
    missing.add('Bank or UPI details');
  }
  return missing;
}

/// "••••1234" for an account number.
String maskAccountNumber(String number) {
  final n = number.trim();
  if (n.length <= 4) return n;
  return '••••${n.substring(n.length - 4)}';
}

/// Name to show: short name, else full name.
String profileDisplayName(UserProfile? p) {
  if (p == null) return '';
  if (p.nickName.trim().isNotEmpty) return p.nickName.trim();
  return p.fullName.trim();
}

/// Round photo or initials.
class ProfileAvatar extends StatelessWidget {
  final UserProfile? profile;
  final double radius;

  const ProfileAvatar({super.key, required this.profile, this.radius = 28});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Uint8List? bytes;
    final b64 = profile?.profilePictureBase64;
    if (b64 != null && b64.isNotEmpty) {
      try {
        bytes = base64Decode(b64);
      } catch (_) {}
    }
    final name = profileDisplayName(profile);
    final initials = name.isEmpty
        ? ''
        : name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    return CircleAvatar(
      radius: radius,
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      backgroundImage: bytes == null ? null : MemoryImage(bytes),
      child: bytes != null
          ? null
          : initials.isEmpty
              ? Icon(Icons.person_outline, size: radius)
              : Text(
                  initials,
                  style: TextStyle(fontSize: radius * 0.7, fontWeight: FontWeight.w600),
                ),
    );
  }
}

/// The user's own details (photo, official, contact, bank, UPI), each a row
/// that opens a full-screen editor. Bank numbers stay masked unless revealed.
class ProfileDetailsScreen extends ConsumerStatefulWidget {
  const ProfileDetailsScreen({super.key});

  @override
  ConsumerState<ProfileDetailsScreen> createState() => _ProfileDetailsScreenState();
}

class _ProfileDetailsScreenState extends ConsumerState<ProfileDetailsScreen> {
  bool _revealAccount = false;

  UserProfile _base(UserProfile? p) =>
      p ??
      UserProfile(
        fullName: '',
        nickName: '',
        employeeId: '',
        email: '',
        phoneNumber: '',
        whatsappNumber: '',
        company: '',
      );

  Future<void> _changePhoto(UserProfile? profile) async {
    final hasPhoto = profile?.profilePictureBase64?.isNotEmpty == true;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, 'pick'),
            ),
            if (hasPhoto)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Remove photo'),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
            const Gap(8),
          ],
        ),
      ),
    );
    if (choice == null) return;
    final notifier = ref.read(userProfileProvider.notifier);
    if (choice == 'remove') {
      final map = _base(profile).toMap()..['profile_picture_base64'] = null;
      await notifier.updateProfile(UserProfile.fromMap(map));
      return;
    }
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) return;
      await notifier.updateProfile(
        _base(profile).copyWith(profilePictureBase64: base64Encode(bytes)),
      );
    } catch (e) {
      debugPrint('Profile photo pick error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't open the gallery. Try again.")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider).value;
    final warn = settingsWarningColor(context);
    final missing = missingReportDetails(profile);
    String join(List<String?> parts) =>
        parts.where((s) => s != null && s.trim().isNotEmpty).map((s) => s!.trim()).join(' · ');

    final officialMissing = missing.where(
      (m) => const ['Full name', 'Employee ID', 'Email', 'Company'].contains(m),
    );
    final official = join([profile?.fullName, profile?.employeeId, profile?.email, profile?.company]);

    final phone = profile?.phoneNumber.trim() ?? '';
    final whatsapp = profile?.whatsappNumber.trim() ?? '';
    final contact = join([
      phone,
      if (profile?.isWhatsappSameAsPhone == true && phone.isNotEmpty)
        'WhatsApp same'
      else if (whatsapp.isNotEmpty)
        'WhatsApp $whatsapp',
    ]);

    final accountNumber = profile?.accountNumber?.trim() ?? '';
    final bankMissing = missing.where(
      (m) => const ['Account holder', 'Account number', 'IFSC', 'Bank name'].contains(m),
    );
    final bank = join([
      profile?.bankName,
      accountNumber.isEmpty ? null : (_revealAccount ? accountNumber : maskAccountNumber(accountNumber)),
      profile?.ifscCode,
    ]);
    final upi = join([profile?.upiId, profile?.upiName]);
    final needsPayment = missing.contains('Bank or UPI details');

    void edit(EditProfileSection s) => showEditProfilePage(context, profile, s);

    return Scaffold(
      backgroundColor: AppDesign.surfaceOf(context),
      appBar: AppBar(
        title: const Text('Profile'),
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
          Center(
            child: Column(
              children: [
                Semantics(
                  button: true,
                  label: 'Change profile photo',
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _changePhoto(profile),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ProfileAvatar(profile: profile, radius: 44),
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: CircleAvatar(
                            radius: 16,
                            backgroundColor: AppDesign.surfaceOf(context),
                            child: CircleAvatar(
                              radius: 14,
                              backgroundColor: Theme.of(context).colorScheme.primary,
                              child: Icon(
                                Icons.photo_camera_outlined,
                                size: 16,
                                color: Theme.of(context).colorScheme.onPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Gap(12),
                Text(
                  profileDisplayName(profile).isEmpty ? 'Your profile' : profileDisplayName(profile),
                  style: AppTextStyles.headline2Of(context),
                  textAlign: TextAlign.center,
                ),
                if (missing.isNotEmpty) ...[
                  const Gap(6),
                  Text(
                    'Missing for reports: ${missing.join(', ')}',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.bodyMediumOf(context).copyWith(
                      color: warn,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Gap(24),
          SettingsSection(
            title: 'Details',
            children: [
              SettingsTile(
                icon: Icons.badge_outlined,
                title: 'Official details',
                subtitle: officialMissing.isNotEmpty
                    ? 'Missing: ${officialMissing.join(', ')}'
                    : official,
                subtitleColor: officialMissing.isNotEmpty ? warn : null,
                onTap: () => edit(EditProfileSection.official),
              ),
              SettingsTile(
                icon: Icons.phone_outlined,
                title: 'Contact',
                subtitle: contact.isEmpty ? 'Not added' : contact,
                onTap: () => edit(EditProfileSection.contact),
              ),
            ],
          ),
          SettingsSection(
            title: 'Reimbursement',
            children: [
              SettingsTile(
                icon: Icons.account_balance_outlined,
                title: 'Bank account',
                subtitle: bankMissing.isNotEmpty
                    ? 'Missing: ${bankMissing.join(', ')}'
                    : needsPayment
                        ? 'Add a bank account or UPI ID'
                        : (bank.isEmpty ? 'Not added' : bank),
                subtitleColor: bankMissing.isNotEmpty || needsPayment ? warn : null,
                onTap: () => edit(EditProfileSection.bank),
                trailing: accountNumber.isEmpty || bankMissing.isNotEmpty
                    ? null
                    : IconButton(
                        tooltip: _revealAccount ? 'Hide account number' : 'Show account number',
                        icon: Icon(_revealAccount
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined),
                        onPressed: () => setState(() => _revealAccount = !_revealAccount),
                      ),
              ),
              SettingsTile(
                icon: Icons.qr_code_2_outlined,
                title: 'UPI',
                subtitle: upi.isEmpty ? 'Not added' : upi,
                onTap: () => edit(EditProfileSection.upi),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
