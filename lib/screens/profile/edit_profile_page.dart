import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../../models/user_profile.dart';
import '../../providers/user_provider.dart';
import '../../widgets/compact_switch.dart';

enum EditProfileSection { official, contact, bank, upi }

String editProfileTitle(EditProfileSection section) {
  switch (section) {
    case EditProfileSection.official:
      return 'Official details';
    case EditProfileSection.contact:
      return 'Contact';
    case EditProfileSection.bank:
      return 'Bank account';
    case EditProfileSection.upi:
      return 'UPI';
  }
}

/// Opens the full-screen editor for one part of the profile.
Future<void> showEditProfilePage(
  BuildContext context,
  UserProfile? profile,
  EditProfileSection section,
) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => EditProfilePage(profile: profile, section: section),
    ),
  );
}

final _ifscPattern = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');
final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
final _upiPattern = RegExp(r'^[\w.\-]{2,}@[a-zA-Z][a-zA-Z0-9]+$');
final _phonePattern = RegExp(r'^\+?[0-9][0-9 ]{8,15}$');
final _accountPattern = RegExp(r'^[0-9]{6,20}$');

/// Full-screen form (Material 3) for one profile section, with Cancel and
/// Save at the bottom and a prompt before discarding changes.
class EditProfilePage extends ConsumerStatefulWidget {
  final UserProfile? profile;
  final EditProfileSection section;

  const EditProfilePage({super.key, this.profile, required this.section});

  @override
  ConsumerState<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends ConsumerState<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _c;
  late final Map<String, String> _initial;
  late bool _isWhatsappSame;
  late final bool _initialWhatsappSame;
  bool _showAccountNumber = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _initial = {
      'nickName': p?.nickName ?? '',
      'fullName': p?.fullName ?? '',
      'employeeId': p?.employeeId ?? '',
      'email': p?.email ?? '',
      'company': p?.company ?? '',
      'phone': p?.phoneNumber ?? '',
      'whatsapp': p?.whatsappNumber ?? '',
      'accountName': p?.accountName ?? '',
      'accountNumber': p?.accountNumber ?? '',
      'ifsc': p?.ifscCode ?? '',
      'bankName': p?.bankName ?? '',
      'branch': p?.branch ?? '',
      'upiId': p?.upiId ?? '',
      'upiName': p?.upiName ?? '',
    };
    _c = {for (final e in _initial.entries) e.key: TextEditingController(text: e.value)};
    _isWhatsappSame = p?.isWhatsappSameAsPhone ?? false;
    _initialWhatsappSame = _isWhatsappSame;
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _isDirty =>
      _isWhatsappSame != _initialWhatsappSame ||
      _initial.entries.any((e) => _c[e.key]!.text != e.value);

  String _t(String key) => _c[key]!.text.trim();

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final p = widget.profile;
    final profile = UserProfile(
      fullName: _t('fullName'),
      nickName: _t('nickName'),
      employeeId: _t('employeeId'),
      email: _t('email'),
      company: _t('company'),
      phoneNumber: _t('phone'),
      whatsappNumber: _isWhatsappSame ? _t('phone') : _t('whatsapp'),
      isWhatsappSameAsPhone: _isWhatsappSame,
      profilePictureBase64: p?.profilePictureBase64,
      accountName: _t('accountName'),
      accountNumber: _t('accountNumber'),
      ifscCode: _t('ifsc').toUpperCase(),
      bankName: _t('bankName'),
      branch: _t('branch'),
      upiId: _t('upiId'),
      upiName: _t('upiName'),
    );
    await ref.read(userProfileProvider.notifier).updateProfile(profile);
    if (!mounted) return;
    _initial.updateAll((k, _) => _c[k]!.text); // saved: nothing to discard
    Navigator.of(context).pop();
  }

  Future<bool> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('Your changes to these details will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (!_isDirty || await _confirmDiscard()) {
          if (context.mounted) {
            _initial.updateAll((k, _) => _c[k]!.text);
            _isWhatsappSame = _initialWhatsappSame;
            Navigator.of(context).pop();
          }
        }
      },
      child: Scaffold(
        backgroundColor: AppDesign.surfaceOf(context),
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.maybePop(context),
          ),
          title: Text(editProfileTitle(widget.section)),
          backgroundColor: AppDesign.surfaceOf(context),
          surfaceTintColor: Colors.transparent,
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: _fields(context),
          ),
        ),
        bottomNavigationBar: _bottomBar(context),
      ),
    );
  }

  Widget _bottomBar(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppDesign.surfaceElevatedOf(context),
        border: Border(top: BorderSide(color: AppDesign.borderOf(context))),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving ? null : () => Navigator.maybePop(context),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  child: const Text('Cancel', style: TextStyle(fontSize: 16)),
                ),
              ),
              const Gap(12),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  child: _saving
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save', style: TextStyle(fontSize: 16)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(
    String key,
    String label, {
    IconData? icon,
    String? helper,
    bool required = false,
    TextInputType? keyboard,
    TextCapitalization caps = TextCapitalization.none,
    List<TextInputFormatter>? formatters,
    String? Function(String value)? check,
    Iterable<String>? autofill,
    bool obscure = false,
    Widget? suffix,
    bool enabled = true,
    ValueChanged<String>? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: _c[key],
        enabled: enabled,
        keyboardType: keyboard,
        textCapitalization: caps,
        inputFormatters: formatters,
        autofillHints: autofill,
        obscureText: obscure,
        textInputAction: TextInputAction.next,
        onChanged: onChanged,
        decoration: InputDecoration(
          labelText: required ? label : '$label (optional)',
          helperText: helper,
          prefixIcon: icon == null ? null : Icon(icon, size: 20),
          suffixIcon: suffix,
          border: const OutlineInputBorder(),
        ),
        validator: (raw) {
          final v = (raw ?? '').trim();
          if (v.isEmpty) return required ? 'Enter $label' : null;
          return check?.call(v);
        },
      ),
    );
  }

  Widget _note(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Text(
        text,
        style: AppTextStyles.bodyMediumOf(context).copyWith(
          color: AppDesign.textSecondaryOf(context),
        ),
      ),
    );
  }

  List<Widget> _fields(BuildContext context) {
    switch (widget.section) {
      case EditProfileSection.official:
        return [
          _note(context, 'These appear on your Excel and PDF trip reports.'),
          _field('fullName', 'Full name (as in company records)',
              icon: Icons.person_outline,
              required: true,
              caps: TextCapitalization.words,
              autofill: const [AutofillHints.name]),
          _field('nickName', 'Short name',
              icon: Icons.face_outlined,
              helper: 'Shown in the app instead of your full name',
              caps: TextCapitalization.words,
              autofill: const [AutofillHints.nickname]),
          _field('employeeId', 'Employee ID',
              icon: Icons.badge_outlined, required: true, caps: TextCapitalization.characters),
          _field('email', 'Official email',
              icon: Icons.email_outlined,
              required: true,
              keyboard: TextInputType.emailAddress,
              autofill: const [AutofillHints.email],
              check: (v) => _emailPattern.hasMatch(v) ? null : 'Enter a valid email, like name@company.com'),
          _field('company', 'Company',
              icon: Icons.business_outlined,
              required: true,
              caps: TextCapitalization.words,
              autofill: const [AutofillHints.organizationName]),
        ];
      case EditProfileSection.contact:
        String? phoneCheck(String v) =>
            _phonePattern.hasMatch(v) ? null : 'Enter a valid phone number';
        return [
          _field('phone', 'Phone number',
              icon: Icons.phone_outlined,
              keyboard: TextInputType.phone,
              autofill: const [AutofillHints.telephoneNumber],
              check: phoneCheck,
              onChanged: (v) {
                if (_isWhatsappSame) _c['whatsapp']!.text = v;
              }),
          CompactSwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('WhatsApp uses the same number'),
            value: _isWhatsappSame,
            onChanged: (v) => setState(() {
              _isWhatsappSame = v;
              if (v) _c['whatsapp']!.text = _c['phone']!.text;
            }),
          ),
          const Gap(8),
          if (!_isWhatsappSame)
            _field('whatsapp', 'WhatsApp number',
                icon: Icons.chat_bubble_outline,
                keyboard: TextInputType.phone,
                check: phoneCheck),
        ];
      case EditProfileSection.bank:
        return [
          _note(context, 'Used on your reports so the company can reimburse you.'),
          _field('accountName', 'Account holder name',
              icon: Icons.account_circle_outlined, caps: TextCapitalization.words),
          _field('accountNumber', 'Account number',
              icon: Icons.account_balance_outlined,
              keyboard: TextInputType.number,
              formatters: [FilteringTextInputFormatter.digitsOnly],
              obscure: !_showAccountNumber,
              check: (v) => _accountPattern.hasMatch(v) ? null : 'Account numbers have 6 to 20 digits',
              suffix: IconButton(
                tooltip: _showAccountNumber ? 'Hide number' : 'Show number',
                icon: Icon(_showAccountNumber
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined),
                onPressed: () => setState(() => _showAccountNumber = !_showAccountNumber),
              )),
          _field('ifsc', 'IFSC code',
              icon: Icons.tag,
              helper: '11 characters, like HDFC0001234',
              caps: TextCapitalization.characters,
              formatters: [
                LengthLimitingTextInputFormatter(11),
                _UpperCaseFormatter(),
              ],
              check: (v) => _ifscPattern.hasMatch(v.toUpperCase())
                  ? null
                  : 'IFSC is 4 letters, 0, then 6 letters or digits'),
          _field('bankName', 'Bank name',
              icon: Icons.account_balance_outlined, caps: TextCapitalization.words),
          _field('branch', 'Branch',
              icon: Icons.location_on_outlined, caps: TextCapitalization.words),
        ];
      case EditProfileSection.upi:
        return [
          _note(context, 'Optional. Shown on reports if your company reimburses through UPI.'),
          _field('upiId', 'UPI ID',
              icon: Icons.alternate_email_outlined,
              keyboard: TextInputType.emailAddress,
              check: (v) => _upiPattern.hasMatch(v) ? null : 'Enter a UPI ID like name@okbank'),
          _field('upiName', 'Name on UPI',
              icon: Icons.person_pin_outlined, caps: TextCapitalization.words),
        ];
    }
  }
}

class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}
