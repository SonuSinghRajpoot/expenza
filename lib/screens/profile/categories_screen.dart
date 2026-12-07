import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../core/constants/category_settings.dart';
import '../../core/constants/expense_constants.dart';
import '../../core/constants/expense_icons.dart';
import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../../widgets/compact_switch.dart';
import '../../widgets/expense_icon.dart';
import 'settings_widgets.dart';

/// Settings › Categories: turn built-in heads and sub-heads on or off on
/// this device, and give sub-heads your own SVG icons.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  /// Settings subtitle, e.g. "All on" or "3 turned off · 2 custom icons".
  static String summary(CategorySettings s) {
    final parts = <String>[
      if (s.disabledCount == 0) 'All on' else '${s.disabledCount} turned off',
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
              "Turn off what you don't use. It's hidden when you add an expense and from AI-Scan; "
              'expenses that already use it keep it. These settings stay on this phone.',
              style: AppTextStyles.bodyMediumOf(context).copyWith(color: AppDesign.textSecondaryOf(context)),
            ),
          ),
          SettingsSection(
            title: 'Categories',
            children: [for (final head in ExpenseConstants.heads) _HeadRow(head: head, settings: settings)],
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
        content: const Text('All categories and sub-categories are turned back on, and custom icons are removed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Reset')),
        ],
      ),
    );
    if (ok == true) await ref.read(categorySettingsProvider.notifier).resetAll();
  }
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
    final subs = ExpenseConstants.subHeads[head] ?? const <String>[];
    final subsOn = subs.where((s) => settings.isSubHeadEnabled(head, s)).length;
    final custom = subs.where((s) => settings.svgFor(head, s) != null).length;
    final subtitle = !on
        ? 'Off'
        : [
            subsOn == subs.length
                ? 'All ${subs.length} sub-categories on'
                : '$subsOn of ${subs.length} sub-categories on',
            if (custom > 0) '$custom custom ${custom == 1 ? 'icon' : 'icons'}',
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

/// One head's sub-categories: on/off and custom icons.
class CategoryHeadScreen extends ConsumerWidget {
  final String head;

  const CategoryHeadScreen({super.key, required this.head});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(categorySettingsProvider);
    final notifier = ref.read(categorySettingsProvider.notifier);
    final headOn = settings.isHeadEnabled(head);
    final subs = ExpenseConstants.subHeads[head] ?? const <String>[];
    return Scaffold(
      backgroundColor: AppDesign.surfaceOf(context),
      appBar: AppBar(
        title: Text(head, style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: AppDesign.surfaceOf(context),
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppDesign.screenHorizontalPadding, 4, AppDesign.screenHorizontalPadding, 32),
        children: [
          OutlinedCard(
            child: CompactSwitchListTile(
              title: Text('Use $head', style: const TextStyle(fontWeight: FontWeight.w500)),
              subtitle: Text(
                headOn ? 'Shown when adding expenses and to AI-Scan' : 'Hidden when adding expenses and from AI-Scan',
              ),
              value: headOn,
              onChanged: (v) => _change(context, () => notifier.setHeadEnabled(head, v)),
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
                      subtitle: custom ? 'Custom icon' : 'Built-in icon',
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
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              headOn
                  ? 'Tap a sub-category to paste your own SVG icon.'
                  : 'Turn on $head to change its sub-categories. You can still set icons.',
              style: AppTextStyles.captionOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet to paste SVG code for a sub-head's icon, with a preview.
Future<void> showSvgIconSheet(BuildContext context, {required String head, required String subHead}) {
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
  final String subHead;

  const _SvgIconSheet({required this.head, required this.subHead});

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

  Future<void> _useBuiltIn() async {
    await ref.read(categorySettingsProvider.notifier).setSvgIcon(widget.head, widget.subHead, null);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final color = getExpenseHeadColor(widget.head);
    final hasSaved = ref.watch(categorySettingsProvider).svgFor(widget.head, widget.subHead) != null;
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
              'Icon for ${widget.subHead}',
              style: AppTextStyles.headline1Of(context).copyWith(fontSize: 22, fontWeight: FontWeight.w600),
            ),
            Text('${widget.head} sub-category', style: AppTextStyles.captionOf(context)),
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
          ],
        ),
      ),
    );
  }
}
