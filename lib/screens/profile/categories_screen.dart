import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../core/constants/category_settings.dart';
import '../../core/constants/expense_icons.dart';
import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../../widgets/compact_switch.dart';
import '../../widgets/expense_icon.dart';
import 'settings_widgets.dart';

/// Settings › Categories: turn heads and sub-heads on or off on this
/// device, add your own, and give them your own SVG icons.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  /// Colours offered for a new category.
  static const List<int> palette = [
    0xFF0D9488, // teal
    0xFF4F46E5, // indigo
    0xFFDB2777, // pink
    0xFFD97706, // amber
    0xFF0284C7, // sky
    0xFF7C3AED, // violet
    0xFF65A30D, // lime
    0xFF475569, // slate
  ];

  /// Settings subtitle, e.g. "All on · 2 added · 1 custom icon".
  static String summary(CategorySettings s) {
    final parts = <String>[
      if (s.disabledCount == 0) 'All on' else '${s.disabledCount} turned off',
      if (s.addedCount > 0) '${s.addedCount} added',
      if (s.svgIcons.length == 1) '1 custom icon',
      if (s.svgIcons.length > 1) '${s.svgIcons.length} custom icons',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(categorySettingsProvider);
    return Scaffold(
      backgroundColor: AppDesign.surfaceOf(context),
      appBar: AppBar(
        title: const Text('Categories', style: TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: AppDesign.surfaceOf(context),
        surfaceTintColor: Colors.transparent,
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (_) => _confirmReset(context, ref),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'reset', enabled: !settings.isDefault, child: const Text('Reset to defaults')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppDesign.screenHorizontalPadding, 4, AppDesign.screenHorizontalPadding, 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 20),
            child: Text(
              "Add your own categories, or turn off what you don't use. Turned-off ones are hidden when you "
              'add an expense and from AI-Scan; expenses that already use them keep them. '
              'These settings stay on this phone.',
              style: AppTextStyles.bodyMediumOf(context).copyWith(color: AppDesign.textSecondaryOf(context)),
            ),
          ),
          SettingsSection(
            title: 'Categories',
            children: [
              for (final head in settings.allHeads) _HeadRow(head: head, settings: settings),
              _AddRow(label: 'Add category', onTap: () => _addHead(context, ref)),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset categories?'),
        content: const Text(
          'All built-in categories and sub-categories are turned back on, and custom icons are removed. '
          'Categories you added are removed too; expenses that use them keep them.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Reset')),
        ],
      ),
    );
    if (ok == true) await ref.read(categorySettingsProvider.notifier).resetAll();
  }

  Future<void> _addHead(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(categorySettingsProvider);
    final used = settings.customHeads.map((c) => c.color).toSet();
    final result = await showDialog<({String name, int color})>(
      context: context,
      builder: (_) => _NameDialog(
        title: 'New category',
        label: 'Category name',
        hint: 'e.g. Training',
        action: 'Add',
        validate: settings.newHeadError,
        initialColor: palette.firstWhere((c) => !used.contains(c), orElse: () => palette.first),
      ),
    );
    if (result == null || !context.mounted) return;
    await _change(context, () async {
      final head = await ref.read(categorySettingsProvider.notifier).addHead(result.name, result.color);
      if (context.mounted) {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => CategoryHeadScreen(head: head)));
      }
    });
  }
}

/// "Add …" row at the end of a list.
class _AddRow extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _AddRow({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: primary.withValues(alpha: 0.10), shape: BoxShape.circle),
                  child: Icon(Icons.add_rounded, size: 20, color: primary),
                ),
                const Gap(16),
                Expanded(
                  child: Text(
                    label,
                    style: AppTextStyles.bodyLargeOf(
                      context,
                    ).copyWith(fontSize: 16, fontWeight: FontWeight.w600, color: primary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks for a name (and a colour for a new category).
class _NameDialog extends StatefulWidget {
  final String title;
  final String label;
  final String hint;
  final String action;
  final String? Function(String) validate;

  /// Shows the colour picker when set.
  final int? initialColor;

  const _NameDialog({
    required this.title,
    required this.label,
    required this.hint,
    required this.action,
    required this.validate,
    this.initialColor,
  });

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _name = TextEditingController();
  String? _error;
  int? _color;

  @override
  void initState() {
    super.initState();
    _color = widget.initialColor;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final error = widget.validate(_name.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, (name: _name.text.trim(), color: _color ?? CategoriesScreen.palette.first));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: CategorySettings.maxNameLength,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(labelText: widget.label, hintText: widget.hint, errorText: _error),
          ),
          if (_color != null) ...[
            const Gap(8),
            Text('Colour', style: AppTextStyles.captionOf(context)),
            const Gap(8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in CategoriesScreen.palette)
                  Semantics(
                    label: 'Colour ${CategoriesScreen.palette.indexOf(c) + 1}',
                    selected: c == _color,
                    button: true,
                    child: InkResponse(
                      onTap: () => setState(() => _color = c),
                      radius: 22,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: c == _color
                              ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 3)
                              : null,
                        ),
                        child: c == _color ? const Icon(Icons.check_rounded, size: 18, color: Colors.white) : null,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: Text(widget.action)),
      ],
    );
  }
}

/// Asks before deleting something the user added.
Future<bool> _confirmDelete(BuildContext context, {required String title, required String message}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Runs a settings change and shows why if it was refused.
Future<void> _change(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } on CategoryChangeError catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(e.message)));
  }
}

/// The category colour in a soft circle, faded when the row is off.
class _CategoryAvatar extends StatelessWidget {
  final String head;
  final String? subHead;
  final bool enabled;

  const _CategoryAvatar({required this.head, this.subHead, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    final color = enabled ? getExpenseHeadColor(head) : AppDesign.textTertiaryOf(context);
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
      alignment: Alignment.center,
      child: ExpenseIcon(head: head, subHead: subHead, size: 20, color: color),
    );
  }
}

class _HeadRow extends ConsumerWidget {
  final String head;
  final CategorySettings settings;

  const _HeadRow({required this.head, required this.settings});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = settings.isHeadEnabled(head);
    final subs = settings.subHeadsOf(head);
    final subsOn = subs.where((s) => settings.isSubHeadEnabled(head, s)).length;
    final custom = [null, ...subs].where((s) => settings.svgFor(head, s) != null).length;
    final subtitle = [
      if (settings.isCustomHead(head)) 'Added by you',
      if (!on)
        'Off'
      else if (subs.isEmpty)
        'No sub-categories yet'
      else if (subsOn == subs.length)
        subs.length == 1 ? '1 sub-category' : 'All ${subs.length} sub-categories on'
      else
        '$subsOn of ${subs.length} sub-categories on',
      if (on && custom > 0) '$custom custom ${custom == 1 ? 'icon' : 'icons'}',
    ].join(' · ');
    return Semantics(
      button: true,
      hint: 'Opens $head sub-categories',
      child: SettingsTile(
        leading: _CategoryAvatar(head: head, enabled: on),
        title: head,
        subtitle: subtitle,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CategoryHeadScreen(head: head))),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              label: 'Use $head',
              child: CompactSwitch(
                value: on,
                onChanged: (v) =>
                    _change(context, () => ref.read(categorySettingsProvider.notifier).setHeadEnabled(head, v)),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppDesign.textTertiaryOf(context)),
          ],
        ),
      ),
    );
  }
}

/// One head: on/off, its icon, and its sub-categories (on/off, icons, add,
/// delete the ones you added).
class CategoryHeadScreen extends ConsumerWidget {
  final String head;

  const CategoryHeadScreen({super.key, required this.head});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(categorySettingsProvider);
    final notifier = ref.read(categorySettingsProvider.notifier);
    final headOn = settings.isHeadEnabled(head);
    final subs = settings.subHeadsOf(head);
    final isCustom = settings.isCustomHead(head);
    // Deleted from another screen (or reset): nothing left to show.
    if (!settings.allHeads.contains(head)) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This category was removed.')),
      );
    }
    return Scaffold(
      backgroundColor: AppDesign.surfaceOf(context),
      appBar: AppBar(
        title: Text(head, style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: AppDesign.surfaceOf(context),
        surfaceTintColor: Colors.transparent,
        actions: [
          if (isCustom)
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (_) => _deleteHead(context, ref),
              itemBuilder: (_) => const [PopupMenuItem(value: 'delete', child: Text('Delete category'))],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppDesign.screenHorizontalPadding, 4, AppDesign.screenHorizontalPadding, 32),
        children: [
          OutlinedCard(
            child: Column(
              children: [
                CompactSwitchListTile(
                  title: Text('Use $head', style: const TextStyle(fontWeight: FontWeight.w500)),
                  subtitle: Text(
                    headOn
                        ? 'Shown when adding expenses and to AI-Scan'
                        : 'Hidden when adding expenses and from AI-Scan',
                  ),
                  value: headOn,
                  onChanged: (v) => _change(context, () => notifier.setHeadEnabled(head, v)),
                ),
                Divider(height: 1, color: AppDesign.borderOf(context)),
                SettingsTile(
                  leading: _CategoryAvatar(head: head, enabled: headOn),
                  title: 'Category icon',
                  subtitle: settings.svgFor(head, null) != null ? 'Custom icon' : 'Built-in icon',
                  onTap: () => showSvgIconSheet(context, head: head),
                ),
              ],
            ),
          ),
          const Gap(24),
          SettingsSection(
            title: 'Sub-categories',
            children: [
              for (final sub in subs)
                Builder(
                  builder: (context) {
                    final on = settings.isSubHeadEnabled(head, sub);
                    final custom = settings.svgFor(head, sub) != null;
                    return SettingsTile(
                      leading: _CategoryAvatar(head: head, subHead: sub, enabled: headOn && on),
                      title: sub,
                      subtitle: [
                        if (settings.isCustomSubHead(head, sub)) 'Added by you',
                        custom
                            ? 'Custom icon'
                            : settings.svgFor(head, null) != null && !hasBuiltInSubHeadIcon(head, sub)
                            ? "Category's icon"
                            : 'Built-in icon',
                      ].join(' · '),
                      onTap: () => showSvgIconSheet(context, head: head, subHead: sub),
                      trailing: Semantics(
                        label: 'Use $sub',
                        child: CompactSwitch(
                          value: on,
                          onChanged: headOn
                              ? (v) => _change(context, () => notifier.setSubHeadEnabled(head, sub, v))
                              : null,
                        ),
                      ),
                    );
                  },
                ),
              _AddRow(label: 'Add sub-category', onTap: () => _addSubHead(context, ref)),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              headOn
                  ? 'Tap a sub-category to paste your own SVG icon${subs.any((s) => settings.isCustomSubHead(head, s)) ? ' or delete one you added' : ''}.'
                  : 'Turn on $head to switch its sub-categories on or off. You can still add them and set icons.',
              style: AppTextStyles.captionOf(context),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _addSubHead(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(categorySettingsProvider);
    final result = await showDialog<({String name, int color})>(
      context: context,
      builder: (_) => _NameDialog(
        title: 'New $head sub-category',
        label: 'Sub-category name',
        hint: head == 'Travel' ? 'e.g. Metro' : 'e.g. Parking',
        action: 'Add',
        validate: (name) => settings.newSubHeadError(head, name),
      ),
    );
    if (result == null || !context.mounted) return;
    await _change(context, () => ref.read(categorySettingsProvider.notifier).addSubHead(head, result.name));
  }

  Future<void> _deleteHead(BuildContext context, WidgetRef ref) async {
    final ok = await _confirmDelete(
      context,
      title: 'Delete $head?',
      message: '$head and its sub-categories are removed from this phone. Expenses that already use it keep it.',
    );
    if (!ok || !context.mounted) return;
    await _change(context, () async {
      await ref.read(categorySettingsProvider.notifier).deleteHead(head);
      if (context.mounted) Navigator.pop(context);
    });
  }
}

/// Bottom sheet to paste SVG code for a sub-head's icon (or the head's,
/// when [subHead] is null), with a preview. Sub-heads the user added can be
/// deleted here too.
Future<void> showSvgIconSheet(BuildContext context, {required String head, String? subHead}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _SvgIconSheet(head: head, subHead: subHead),
  );
}

class _SvgIconSheet extends ConsumerStatefulWidget {
  final String head;
  final String? subHead;

  const _SvgIconSheet({required this.head, this.subHead});

  @override
  ConsumerState<_SvgIconSheet> createState() => _SvgIconSheetState();
}

class _SvgIconSheetState extends ConsumerState<_SvgIconSheet> {
  late final TextEditingController _code;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _code = TextEditingController(text: ref.read(categorySettingsProvider).svgFor(widget.head, widget.subHead) ?? '');
    _code.addListener(() => setState(() => _error = null));
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (!mounted) return;
    if (text == null || text.isEmpty) {
      setState(() => _error = 'The clipboard is empty. Copy the SVG code first.');
      return;
    }
    _code.text = text;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final error = await validateSvgIcon(_code.text);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _error = error;
        _saving = false;
      });
      return;
    }
    await ref.read(categorySettingsProvider.notifier).setSvgIcon(widget.head, widget.subHead, _code.text);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final sub = widget.subHead!;
    final ok = await _confirmDelete(
      context,
      title: 'Delete $sub?',
      message: '$sub is removed from ${widget.head} on this phone. Expenses that already use it keep it.',
    );
    if (!ok || !mounted) return;
    await _change(context, () async {
      await ref.read(categorySettingsProvider.notifier).deleteSubHead(widget.head, sub);
      if (mounted) Navigator.pop(context);
    });
  }

  Future<void> _useBuiltIn() async {
    await ref.read(categorySettingsProvider.notifier).setSvgIcon(widget.head, widget.subHead, null);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final color = getExpenseHeadColor(widget.head);
    final settings = ref.watch(categorySettingsProvider);
    final hasSaved = settings.svgFor(widget.head, widget.subHead) != null;
    final sub = widget.subHead;
    final canDelete = sub != null && settings.isCustomSubHead(widget.head, sub);
    final name = sub ?? widget.head;
    final code = _code.text.trim();
    final builtIn = Icon(getExpenseIcon(widget.head, widget.subHead), size: 28, color: color);
    final preview = code.isEmpty || !code.contains('<svg')
        ? builtIn
        : SvgIconView(
            svg: code,
            size: 28,
            color: color,
            fallback: Icon(Icons.broken_image_outlined, size: 28, color: color),
          );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Icon for $name',
              style: AppTextStyles.headline1Of(context).copyWith(fontSize: 22, fontWeight: FontWeight.w600),
            ),
            Text(sub == null ? 'Category' : '${widget.head} sub-category', style: AppTextStyles.captionOf(context)),
            const Gap(20),
            Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: preview,
                ),
                const Gap(16),
                Expanded(
                  child: Text(
                    code.isEmpty
                        ? 'Showing the built-in icon. Paste SVG code to use your own.'
                        : 'Preview. Icons are drawn in the category colour, so simple one-colour icons work best.',
                    style: AppTextStyles.bodyMediumOf(context).copyWith(color: AppDesign.textSecondaryOf(context)),
                  ),
                ),
              ],
            ),
            const Gap(20),
            TextField(
              controller: _code,
              minLines: 4,
              maxLines: 8,
              keyboardType: TextInputType.multiline,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              decoration: InputDecoration(
                labelText: 'SVG code',
                hintText: '<svg viewBox="0 0 24 24">…</svg>',
                alignLabelWithHint: true,
                errorText: _error,
                errorMaxLines: 3,
                border: const OutlineInputBorder(),
                suffixIcon: code.isEmpty
                    ? null
                    : IconButton(tooltip: 'Clear', icon: const Icon(Icons.clear), onPressed: _code.clear),
              ),
            ),
            const Gap(8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _paste,
                icon: const Icon(Icons.content_paste_rounded, size: 18),
                label: const Text('Paste from clipboard'),
              ),
            ),
            const Gap(16),
            // Stacks the buttons when they don't fit side by side (large text).
            OverflowBar(
              alignment: hasSaved ? MainAxisAlignment.spaceBetween : MainAxisAlignment.end,
              overflowAlignment: OverflowBarAlignment.end,
              overflowSpacing: 8,
              children: [
                if (hasSaved)
                  TextButton(onPressed: _saving ? null : _useBuiltIn, child: const Text('Use built-in icon')),
                FilledButton(onPressed: _saving || code.isEmpty ? null : _save, child: const Text('Save icon')),
              ],
            ),
            if (canDelete) ...[
              const Gap(12),
              Divider(color: AppDesign.borderOf(context)),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                  onPressed: _saving ? null : _delete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Delete sub-category'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
