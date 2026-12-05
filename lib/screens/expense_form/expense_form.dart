import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';
import '../../core/utils/image_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/expense.dart';
import '../../models/trip.dart';
import '../../providers/trip_provider.dart';
import '../../core/constants/expense_constants.dart';
import 'package:collection/collection.dart';
import '../../services/gemini_service.dart';
import '../../data/repositories/gemini_repository.dart';
import '../../providers/gemini_provider.dart';
import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/services/error_handler.dart';
import '../../core/utils/permission_utils.dart';
import '../../core/utils/indian_city_resolver.dart';
import '../../core/utils/remark_builder.dart';
import '../../core/services/pdf_import.dart';
import 'widgets/image_viewer_dialog.dart';

class ExpenseFormScreen extends ConsumerStatefulWidget {
  final int tripId;
  final Expense? expense;
  final String? initialHead;
  final String? initialSubHead;
  final Map<String, dynamic>? initialData;

  const ExpenseFormScreen({
    super.key,
    required this.tripId,
    this.expense,
    this.initialHead,
    this.initialSubHead,
    this.initialData,
  });

  @override
  ConsumerState<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends ConsumerState<ExpenseFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _amountController;
  late TextEditingController _cityController;
  late TextEditingController _toCityController;
  late TextEditingController _notesController;
  late TextEditingController _paxController;

  String _selectedHead = 'Food';

  String? _selectedSubHead;
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now();
  List<String> _billPaths = []; // Multiple bill images/pages

  /// While true, the notes field shows the remark generated from the current
  /// field values and updates as they change. It turns false as soon as the
  /// user types their own notes.
  bool _remarkIsAuto = true;
  String? _lastAutoRemark;

  /// Text the AI read for a city that is not a recognised Indian city. Shown
  /// as a hint under the empty field so the user can pick the right city.
  String? _fromCityHint;
  String? _toCityHint;

  /// Unrecognised city names the user explicitly confirmed on save.
  final Set<String> _confirmedUnknownCities = {};

  /// Snapshot of the form right after it opened; back asks before discarding
  /// anything that differs from it.
  String? _initialSnapshot;
  bool _isDirty = false;
  bool _allowPop = false;

  /// Amount: digits with at most one decimal point and two decimals, so
  /// values like "1.2.3" can't be typed (they used to crash Save).
  static final TextInputFormatter _amountFormatter =
      TextInputFormatter.withFunction((oldValue, newValue) {
    return RegExp(r'^\d*\.?\d{0,2}$').hasMatch(newValue.text) ? newValue : oldValue;
  });

  bool get _showPaxField =>
      _selectedHead == 'Accommodation' ||
      _selectedHead == 'Travel' ||
      _selectedHead == 'Food';

  @override
  void initState() {
    super.initState();
    String amountText = '';
    String cityText = '';
    String toCityText = '';
    String notesText = '';
    String paxText = '1';

    if (widget.expense != null) {
      amountText = widget.expense!.amount.toString();
      cityText = widget.expense!.city;
      toCityText = widget.expense!.toCity ?? '';
      notesText = widget.expense!.notes ?? '';
      paxText = widget.expense!.pax?.toString() ?? '1';
      _selectedHead = widget.expense!.head;
      _selectedSubHead = widget.expense!.subHead; // Restore subHead
      _startDate = widget.expense!.startDate;
      _endDate = widget.expense!.endDate;
      _billPaths = List<String>.from(widget.expense!.billPaths);
    } else if (widget.initialData != null) {
      final data = widget.initialData!;

      // Manual entry from the share flow: head / sub-head picked by the user.
      final head = data['head']?.toString();
      if (head != null && ExpenseConstants.heads.contains(head)) {
        _selectedHead = head;
        final subHead = data['subHead']?.toString();
        if ((ExpenseConstants.subHeads[head] ?? const []).contains(subHead)) {
          _selectedSubHead = subHead;
        }
      }

      if (data['billPaths'] != null) {
        _billPaths = List<String>.from(data['billPaths']);
      } else if (data['billPath'] != null) {
        _billPaths = [data['billPath']];
      }
    } else if (widget.initialHead != null) {
      _selectedHead = widget.initialHead!;
      if (widget.initialSubHead != null) {
        _selectedSubHead = widget.initialSubHead;
      }
    }

    _amountController = TextEditingController(text: amountText);
    _cityController = TextEditingController(text: cityText);
    _toCityController = TextEditingController(text: toCityText);
    _notesController = TextEditingController(text: notesText);
    _paxController = TextEditingController(text: paxText);

    // AI result already analysed before opening the form (trip details flow).
    // Dates from it are clamped to the trip range in the post-frame callback.
    final aiResult = widget.initialData?['aiResult'];
    if (widget.expense == null && aiResult is Map<String, dynamic>) {
      _applyAiResult(aiResult);
    }

    // Existing notes stay as written unless they are empty or exactly the
    // remark the current fields would generate.
    _remarkIsAuto = notesText.trim().isEmpty || notesText == _buildRemark();
    _refreshRemark();
    _notesController.addListener(_onNotesChanged);
    _cityController.addListener(_onRemarkInputChanged);
    _toCityController.addListener(_onRemarkInputChanged);
    _paxController.addListener(_onRemarkInputChanged);
    for (final c in [
      _amountController,
      _cityController,
      _toCityController,
      _notesController,
      _paxController,
    ]) {
      c.addListener(_updateDirty);
    }

    // Ensure default dates are within trip date range
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final trip = await _loadTrip();
      if (!mounted) return;
      if (trip != null && widget.expense == null) {
        // Clamp dates to trip range (for both new expenses and initialData)
        setState(() {
          _startDate = _clampDateToTripRange(_startDate, trip);
          _endDate = _clampDateToTripRange(_endDate, trip);
          // Ensure end date is not before start date
          if (_endDate.isBefore(_startDate)) {
            _endDate = _startDate;
          }
        });
      }

      // Baseline for "Discard changes?" (AI results count as changes).
      _initialSnapshot = _formSnapshot();
      _updateDirty();

      // Check for auto-analyze from sharing
      if (widget.initialData?['autoAnalyze'] == true && _billPaths.isNotEmpty) {
        _analyzeSharedFiles();
      }
    });
  }

  /// Loads this expense's trip, waiting for the trip list if it is still
  /// loading (e.g. right after a cold start from a share).
  Future<Trip?> _loadTrip() async {
    try {
      final trips = await ref.read(tripListProvider.future);
      return trips.firstWhereOrNull((t) => t.id == widget.tripId);
    } catch (e) {
      debugPrint('ExpenseForm: could not load trip: $e');
      return null;
    }
  }

  /// Applies a result from [GeminiService.normalizeResult] to the form.
  /// Callers wrap this in setState when the form is already built.
  void _applyAiResult(Map<String, dynamic> result, {Trip? trip}) {
    final amount = result['amount'];
    if (amount is num) {
      _amountController.text = amount == amount.roundToDouble()
          ? amount.toInt().toString()
          : amount.toString();
    }

    final date = DateTime.tryParse(result['date']?.toString() ?? '');
    if (date != null) {
      _startDate = trip != null ? _clampDateToTripRange(date, trip) : date;
      _endDate = _startDate;
    }
    final endDate = DateTime.tryParse(result['endDate']?.toString() ?? '');
    if (endDate != null) {
      _endDate = trip != null ? _clampDateToTripRange(endDate, trip) : endDate;
      if (_endDate.isBefore(_startDate)) _endDate = _startDate;
    }

    final head = result['head'] as String?;
    if (head != null) {
      _selectedHead = head;
      // normalizeResult only returns a sub-head that belongs to the head.
      _selectedSubHead = result['subHead'] as String?;
    }

    final fromCity = result['fromCity'] as String?;
    final toCity = result['toCity'] as String?;
    final rawToCity = result['rawToCity'] as String?;
    _cityController.text = fromCity ?? '';
    // As on manual entry, the destination defaults to the origin (local cab,
    // non-travel bills). If the AI read a destination that is not a recognised
    // city, leave it empty so the hint asks the user to pick one.
    _toCityController.text = toCity ?? (rawToCity != null ? '' : (fromCity ?? ''));
    _fromCityHint = result['rawFromCity'] as String?;
    _toCityHint = rawToCity;

    final pax = result['pax'];
    if (pax is int && pax >= 1) {
      _paxController.text = pax.toString();
    }
  }

  void _onNotesChanged() {
    final text = _notesController.text;
    if (text == _lastAutoRemark) return;
    // Any manual edit stops automatic updates; clearing the field resumes them
    // on the next field change.
    final isAuto = text.trim().isEmpty;
    if (isAuto != _remarkIsAuto) {
      setState(() => _remarkIsAuto = isAuto); // updates the helper text
    }
  }

  void _onRemarkInputChanged() => _refreshRemark();

  String _formSnapshot() => [
        _selectedHead,
        _selectedSubHead ?? '',
        _startDate.toIso8601String(),
        _endDate.toIso8601String(),
        _amountController.text,
        _cityController.text,
        _toCityController.text,
        _paxController.text,
        _notesController.text,
        _billPaths.join('|'),
      ].join('\u0001');

  void _updateDirty() {
    if (!mounted || _initialSnapshot == null) return;
    final dirty = _formSnapshot() != _initialSnapshot;
    if (dirty != _isDirty) setState(() => _isDirty = dirty);
  }

  /// Back / Close: leave straight away, or ask first if anything changed.
  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard changes?'),
        content: Text(
          widget.expense == null
              ? 'This expense has not been saved.'
              : 'Your changes to this expense have not been saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      _allowPop = true;
      Navigator.of(context).pop();
    }
  }

  void _setPax(int value) {
    final next = value < 1 ? 1 : (value > 999 ? 999 : value);
    _paxController.text = '$next';
  }

  String _buildRemark() {
    final isTravel = _selectedHead == 'Travel';
    return RemarkBuilder.build(
      head: _selectedHead,
      subHead: _selectedSubHead,
      fromCity: _displayCity(_cityController.text),
      toCity: isTravel ? _displayCity(_toCityController.text) : null,
      pax: _showPaxField ? int.tryParse(_paxController.text) : null,
    );
  }

  /// Canonical spelling for a recognised city, otherwise the trimmed text.
  String? _displayCity(String text) {
    final t = text.trim();
    if (t.isEmpty) return null;
    return IndianCityResolver.canonicalName(t) ?? t;
  }

  void _refreshRemark() {
    if (!_remarkIsAuto) return;
    final remark = _buildRemark();
    _lastAutoRemark = remark;
    if (_notesController.text != remark) {
      _notesController.text = remark;
    }
  }

  Future<void> _analyzeSharedFiles() async {
    // Show loading
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final geminiRepo = GeminiRepository();
      final keys = await geminiRepo.getKeys();
      final activeKey = keys.firstWhereOrNull((k) => k.isActive);

      if (activeKey == null) {
        if (mounted) {
          Navigator.pop(context); // Pop loader
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No active Gemini API Key found.')),
          );
        }
        return;
      }

      // Shared PDFs are converted to page images here, behind the loader,
      // so the same images are used as evidence and for analysis.
      final imagePaths = await ImageUtils.convertPdfPathsToImages(_billPaths);
      if (imagePaths.isEmpty) {
        if (mounted) {
          Navigator.pop(context); // Pop loader
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No valid images to analyze.'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }
      if (mounted) setState(() => _billPaths = imagePaths);

      // Get trip to access cities (waits if the trip list is still loading)
      final trip = await _loadTrip();
      final tripCities = trip?.cities ?? [];

      final selectedModel = await ref
          .read(geminiModelProvider.future)
          .catchError((_) => GeminiRepository.defaultModel);

      final geminiService = GeminiService();
      // All pages are sent (the service caps at 6) so multi-page tickets and
      // folios are read the same way every time.
      final result = await geminiService.analyzeBill(
        apiKey: activeKey.apiKey,
        imagePaths: imagePaths,
        availableHeads: ExpenseConstants.heads,
        availableSubHeads: ExpenseConstants.subHeads,
        tripLocations: tripCities,
        modelName: selectedModel,
      );

      if (mounted) {
        Navigator.pop(context); // Pop loader

        if (result != null) {
          final normalized = GeminiService.normalizeResult(
            result,
            tripCities: tripCities,
          );
          setState(() => _applyAiResult(normalized, trip: trip));
          _refreshRemark();

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Bill analyzed successfully!')),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not analyze the document.')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // Pop loader
        ErrorHandler.showError(context, e);
      }
    }
  }

  @override
  void dispose() {
    for (final c in [
      _amountController,
      _cityController,
      _toCityController,
      _notesController,
      _paxController,
    ]) {
      c.removeListener(_updateDirty);
    }
    _notesController.removeListener(_onNotesChanged);
    _cityController.removeListener(_onRemarkInputChanged);
    _toCityController.removeListener(_onRemarkInputChanged);
    _paxController.removeListener(_onRemarkInputChanged);
    _amountController.dispose();
    _cityController.dispose();
    _toCityController.dispose();
    _notesController.dispose();
    _paxController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tripsAsync = ref.watch(tripListProvider);
    final trip = tripsAsync.maybeWhen(
      data: (trips) => trips.firstWhere((t) => t.id == widget.tripId),
      orElse: () => null,
    );
    final tripCities = trip?.cities ?? [];

    // Changes made through setState (head, dates, evidence…) are picked up here.
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateDirty());

    return PopScope(
      canPop: _allowPop || !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
      backgroundColor: AppDesign.surfaceOf(context),
      appBar: AppBar(
        leading: CloseButton(onPressed: () => Navigator.maybePop(context)),
        title: Text(widget.expense == null ? 'Add Expense' : 'Edit Expense'),
        actions: [
          if (widget.expense != null)
            IconButton(
              onPressed: _deleteExpense,
              icon: const Icon(Icons.delete_outline, color: Colors.red),
            ),
        ],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: AppDesign.screenPadding,
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildDropdown(
                  key: ValueKey('head_$_selectedHead'),
                  label: 'Expense Head',
                  value: _selectedHead,
                  items: ExpenseConstants.heads,
                  onChanged: (val) {
                    setState(() {
                      _selectedHead = val!;
                      _selectedSubHead = null; // Reset subhead
                      final showPax = val == 'Accommodation' ||
                          val == 'Travel' ||
                          val == 'Food';
                      if (showPax) {
                        final n = int.tryParse(_paxController.text);
                        if (_paxController.text.isEmpty ||
                            n == null ||
                            n < 1) {
                          _paxController.text = '1';
                        }
                      }
                    });
                    _refreshRemark();
                  },
                  // Validate the state value, not the FormField's own copy,
                  // which goes stale when the AI fills the form.
                  validator: (_) => _selectedHead.isEmpty ? 'Required' : null,
                ),
                const Gap(16),
                if (ExpenseConstants.subHeads[_selectedHead] != null)
                  _buildDropdown(
                    // Keyed on the value too, so an AI-filled sub-head is shown
                    // and validated even when the head did not change.
                    key: ValueKey('subhead_${_selectedHead}_$_selectedSubHead'),
                    label: 'Sub Head',
                    value: _selectedSubHead,
                    items: ExpenseConstants.subHeads[_selectedHead]!,
                    onChanged: (val) {
                      setState(() => _selectedSubHead = val);
                      _refreshRemark();
                    },
                    validator: (_) =>
                        (_selectedSubHead == null || _selectedSubHead!.isEmpty)
                        ? 'Required'
                        : null,
                  ),
                if (ExpenseConstants.subHeads[_selectedHead] != null)
                  const Gap(16),
                _buildDatePicker(
                  label: 'Start Date',
                  date: _startDate,
                  onTap: () => _pickDate(true),
                ),
                const Gap(16),
                _buildDatePicker(
                  label: 'End Date',
                  date: _endDate,
                  onTap: () => _pickDate(false),
                ),
                const Gap(16),
                if (_selectedHead == 'Travel') ...[
                  _buildCityDropdown(tripCities, true),
                  const Gap(16),
                  _buildCityDropdown(tripCities, false),
                ] else ...[
                  _buildCityDropdown(tripCities, true),
                ],
                const Gap(16),
                TextFormField(
                  controller: _amountController,
                  decoration: _inputDecoration('Amount', prefix: '₹ '),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: _showPaxField
                      ? TextInputAction.next
                      : TextInputAction.done,
                  inputFormatters: [_amountFormatter],
                  validator: (val) {
                    final text = val?.trim() ?? '';
                    if (text.isEmpty) return 'Required';
                    final amount = double.tryParse(text);
                    if (amount == null) return 'Enter a valid amount';
                    if (amount <= 0) return 'Amount must be more than 0';
                    return null;
                  },
                ),
                if (_showPaxField) ...[
                  const Gap(16),
                  _buildPaxStepper(),
                ],
                const Gap(16),
                TextFormField(
                  controller: _notesController,
                  decoration: _inputDecoration('Notes (Optional)').copyWith(
                    helperText: _remarkIsAuto
                        ? 'Filled automatically from the details above'
                        : null,
                  ),
                  maxLines: 2,
                  textInputAction: TextInputAction.done,
                ),
                const Gap(16),
                _buildSectionHeader('Evidence'),
                _buildEvidenceList(),
                const Gap(16),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppDesign.surfaceElevatedOf(context),
          border: Border(top: BorderSide(color: AppDesign.borderOf(context))),
        ),
        // Stay above the gesture bar / navigation buttons (edge-to-edge).
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: _saveExpense,
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                  ),
                ),
                child: const Text(
                  'Save Expense',
                  style: TextStyle(fontSize: 16),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
    );
  }

  /// Pax with full-size − / + buttons (48 dp); the number can also be typed.
  Widget _buildPaxStepper() {
    final pax = int.tryParse(_paxController.text) ?? 1;
    return TextFormField(
      controller: _paxController,
      textAlign: TextAlign.center,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(3),
      ],
      decoration: _inputDecoration('Pax (number of people)').copyWith(
        prefixIcon: IconButton(
          tooltip: 'One person fewer',
          icon: const Icon(Icons.remove),
          onPressed: pax > 1 ? () => setState(() => _setPax(pax - 1)) : null,
        ),
        suffixIcon: IconButton(
          tooltip: 'One person more',
          icon: const Icon(Icons.add),
          onPressed: pax < 999 ? () => setState(() => _setPax(pax + 1)) : null,
        ),
      ),
      onChanged: (_) => setState(() {}), // refresh the − / + enabled state
      validator: (val) {
        if (!_showPaxField) return null;
        final n = int.tryParse(val ?? '');
        if (n == null || n < 1) return 'At least 1';
        return null;
      },
    );
  }

  InputDecoration _inputDecoration(String label, {String? prefix}) {
    return InputDecoration(
      labelText: label,
      prefixText: prefix,
      filled: true,
      fillColor: AppDesign.surfaceElevatedOf(context),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
        borderSide: BorderSide(color: AppDesign.borderOf(context)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
        borderSide: BorderSide(color: AppDesign.borderOf(context)),
      ),
    );
  }

  Widget _buildCityDropdown(List<String> cities, bool isFrom) {
    // Trip cities first, then every recognised Indian city for search.
    final entries = <String>[...cities];
    final seen = cities.map((c) => c.toLowerCase()).toSet();
    for (final name in IndianCityResolver.allCityNames) {
      if (seen.add(name.toLowerCase())) entries.add(name);
    }
    final hint = isFrom ? _fromCityHint : _toCityHint;
    final controller = isFrom ? _cityController : _toCityController;

    return FormField<String>(
      validator: (_) {
        final text = controller.text.trim();
        if (text.isEmpty) {
          return ExpenseConstants.headsWithOptionalCity.contains(_selectedHead)
              ? null
              : 'Required';
        }
        if (!_isAcceptedCity(text, cities)) {
          return 'Pick a city from the list';
        }
        return null;
      },
      builder: (state) {
        return DropdownMenu<String>(
          // Fill the available width (works in landscape, on foldables and
          // with large text) instead of a width computed from the screen.
          expandedInsets: EdgeInsets.zero,
          controller: controller,
          helperText: hint != null && controller.text.trim().isEmpty
              ? 'AI read "$hint" – not a recognised city. Please pick one.'
              : null,
          label: Text(
            _selectedHead == 'Travel'
                ? (isFrom ? 'From' : 'To')
                : _selectedHead == 'Accommodation'
                    ? 'Location'
                    : ExpenseConstants.headsWithOptionalCity.contains(
                        _selectedHead,
                      )
                    ? 'City (Optional)'
                    : 'City',
          ),
          errorText: state.errorText,
          enableFilter: true,
          requestFocusOnTap: true,
          enableSearch: true,
          // The list holds every Indian city, so keep the panel short enough
          // to sit beside the keyboard and scroll within it.
          menuHeight: (MediaQuery.sizeOf(context).height * 0.35).clamp(
            200.0,
            320.0,
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: AppDesign.surfaceElevatedOf(context),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: AppDesign.borderOf(context)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: AppDesign.borderOf(context)),
            ),
          ),
          textStyle: AppTextStyles.bodyLargeOf(context),
          menuStyle: MenuStyle(
            backgroundColor: WidgetStateProperty.all(AppDesign.surfaceElevatedOf(context)),
            shape: WidgetStateProperty.all(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            elevation: WidgetStateProperty.all(8),
          ),
          onSelected: (newValue) {
            state.didChange(newValue); // clear error on selection
            if (newValue != null) {
              if (isFrom) {
                _fromCityHint = null;
                _cityController.text = newValue;
                // Copy From to To by default
                if (_toCityController.text.isEmpty ||
                    _toCityController.text == _cityController.text) {
                  _toCityController.text = newValue;
                }
              } else {
                _toCityHint = null;
                _toCityController.text = newValue;
              }
              setState(() {});
            }
          },
          dropdownMenuEntries: entries
              .map(
                (e) => DropdownMenuEntry<String>(
                  value: e,
                  label: e,
                  style: MenuItemButton.styleFrom(
                    textStyle: AppTextStyles.bodyLargeOf(context),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }

  /// A city is accepted when it is a recognised Indian city, one of the trip's
  /// cities, or a name the user confirmed on save.
  bool _isAcceptedCity(String text, List<String> tripCities) {
    final lower = text.trim().toLowerCase();
    return IndianCityResolver.canonicalName(text) != null ||
        tripCities.any((c) => c.toLowerCase() == lower) ||
        _confirmedUnknownCities.contains(lower);
  }

  /// Asks once per unrecognised city whether to keep it (e.g. a small town
  /// that is not in the city list). Returns false if the user wants to fix it.
  Future<bool> _confirmUnknownCities(List<String> tripCities) async {
    final texts = <String>{
      _cityController.text.trim(),
      if (_selectedHead == 'Travel') _toCityController.text.trim(),
    }..removeWhere((t) => t.isEmpty || _isAcceptedCity(t, tripCities));

    for (final text in texts) {
      if (!mounted) return false;
      final keep = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Unrecognised city'),
          content: Text(
            '"$text" is not in the list of Indian cities. Use it anyway?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Change'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Use anyway'),
            ),
          ],
        ),
      );
      if (keep != true) return false;
      _confirmedUnknownCities.add(text.toLowerCase());
    }
    return true;
  }

  Widget _buildDropdown({
    Key? key,
    required String label,
    required String? value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
    String? Function(String?)? validator,
  }) {
    return FormField<String>(
      key: key,
      initialValue: value,
      validator: validator,
      builder: (state) {
        return DropdownMenu<String>(
          expandedInsets: EdgeInsets.zero,
          initialSelection: value,
          errorText: state.errorText,
          label: Text(label),
          onSelected: (newValue) {
            onChanged(newValue);
            state.didChange(newValue);
          },
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: AppDesign.surfaceElevatedOf(context),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: AppDesign.borderOf(context)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: AppDesign.borderOf(context)),
            ),
          ),
          textStyle: AppTextStyles.bodyLargeOf(context),
          menuStyle: MenuStyle(
            backgroundColor: WidgetStateProperty.all(AppDesign.surfaceElevatedOf(context)),
            shape: WidgetStateProperty.all(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            elevation: WidgetStateProperty.all(8),
          ),
          dropdownMenuEntries: items
              .map(
                (e) => DropdownMenuEntry<String>(
                  value: e,
                  label: e,
                  style: MenuItemButton.styleFrom(
                    textStyle: AppTextStyles.bodyLargeOf(context),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }

  Widget _buildDatePicker({
    required String label,
    required DateTime date,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: _inputDecoration(label),
        child: Text(
          DateFormat('dd MMM yyyy').format(date),
          style: AppTextStyles.bodyLargeOf(context),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: AppDesign.textSecondaryOf(context),
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  /// Clamps a date to be within the trip's start and end date range.
  DateTime _clampDateToTripRange(DateTime date, Trip trip) {
    DateTime clamped = date;
    
    // Clamp to trip start date
    if (clamped.isBefore(trip.startDate)) {
      clamped = trip.startDate;
    }
    
    // Clamp to trip end date (if exists)
    if (trip.endDate != null && clamped.isAfter(trip.endDate!)) {
      clamped = trip.endDate!;
    }
    
    return clamped;
  }

  /// Returns a valid date for the date picker.
  /// If currentDate is within trip range, returns it.
  /// Otherwise, returns the nearest valid date (today if within range, otherwise trip start date or end date).
  DateTime _getValidInitialDate(DateTime currentDate, bool isStart, Trip trip) {
    // Normalize dates to date-only for comparison
    final currentDateOnly = DateTime(
      currentDate.year,
      currentDate.month,
      currentDate.day,
    );
    final tripStartOnly = DateTime(
      trip.startDate.year,
      trip.startDate.month,
      trip.startDate.day,
    );
    final tripEndOnly = trip.endDate != null
        ? DateTime(
            trip.endDate!.year,
            trip.endDate!.month,
            trip.endDate!.day,
          )
        : null;
    
    // Check if current date is within trip range
    if (currentDateOnly.compareTo(tripStartOnly) >= 0) {
      if (tripEndOnly == null || currentDateOnly.compareTo(tripEndOnly) <= 0) {
        return currentDate;
      }
    }
    
    // Current date is outside trip range, find nearest valid date
    final today = DateTime.now();
    final todayOnly = DateTime(
      today.year,
      today.month,
      today.day,
    );
    
    // If today is within trip range, use today
    if (todayOnly.compareTo(tripStartOnly) >= 0) {
      if (tripEndOnly == null || todayOnly.compareTo(tripEndOnly) <= 0) {
        return today;
      }
    }
    
    // If today is before trip start, use trip start
    if (todayOnly.isBefore(tripStartOnly)) {
      return trip.startDate;
    }
    
    // If today is after trip end (and trip has end date), use trip end
    if (tripEndOnly != null && todayOnly.isAfter(tripEndOnly)) {
      return trip.endDate!;
    }
    
    // Fallback to trip start date
    return trip.startDate;
  }

  Future<void> _pickDate(bool isStart) async {
    final tripsAsync = ref.read(tripListProvider);
    final trip = tripsAsync.maybeWhen(
      data: (trips) => trips.where((t) => t.id == widget.tripId).firstOrNull,
      orElse: () => null,
    );

    final DateTime? picked = await showModalBottomSheet<DateTime>(
      context: context,
      backgroundColor: AppDesign.surfaceElevatedOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(16),
        height: 450,
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppDesign.borderOf(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Gap(16),
            Text(
              isStart ? 'Select Start Date' : 'Select End Date',
              style: AppTextStyles.headline2Of(context).copyWith(
                fontSize: 18,
              ),
            ),
            const Gap(8),
            Expanded(
              child: Builder(
                builder: (builderContext) {
                  final firstDate = trip?.startDate ?? DateTime(2020);
                  final lastDate = trip?.endDate ?? DateTime(2030);
                  final initialDate = trip != null
                      ? _getValidInitialDate(
                          isStart ? _startDate : _endDate,
                          isStart,
                          trip,
                        )
                      : (isStart ? _startDate : _endDate);
                  
                  // Ensure initialDate is within the valid range
                  final validInitialDate = initialDate.isBefore(firstDate)
                      ? firstDate
                      : (initialDate.isAfter(lastDate) ? lastDate : initialDate);
                  
                  return CalendarDatePicker(
                    initialDate: validInitialDate,
                    firstDate: firstDate,
                    lastDate: lastDate,
                    onDateChanged: (date) {
                      Navigator.pop(ctx, date);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (picked != null && trip != null) {
      setState(() {
        if (isStart) {
          // Clamp start date to trip range
          DateTime clampedStart = picked;
          if (clampedStart.isBefore(trip.startDate)) {
            clampedStart = trip.startDate;
          }
          if (trip.endDate != null && clampedStart.isAfter(trip.endDate!)) {
            clampedStart = trip.endDate!;
          }
          _startDate = clampedStart;
          // Smart Logic: Automatically update end date to start date
          _endDate = clampedStart;
        } else {
          // Clamp end date to trip range
          DateTime clampedEnd = picked;
          if (clampedEnd.isBefore(trip.startDate)) {
            clampedEnd = trip.startDate;
          }
          if (trip.endDate != null && clampedEnd.isAfter(trip.endDate!)) {
            clampedEnd = trip.endDate!;
          }
          _endDate = clampedEnd;
          // If end is before start, move start
          if (_endDate.isBefore(_startDate)) _startDate = _endDate;
        }
      });
    }
  }

  Future<void> _deleteExpense() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Expense'),
        content: const Text(
          'Are you sure you want to delete this expense? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await ref
            .read(expensesProvider(widget.tripId).notifier)
            .deleteExpense(widget.expense!.id!);
        if (mounted) {
          _allowPop = true;
          Navigator.pop(context); // Close form
        }
      } catch (e) {
        if (mounted) {
          ErrorHandler.showError(context, e);
        }
      }
    }
  }

  Future<void> _saveExpense() async {
    final tripForCities = await _loadTrip();
    if (!await _confirmUnknownCities(tripForCities?.cities ?? const [])) return;
    if (!mounted) return;
    if (_formKey.currentState!.validate()) {
      final trip = tripForCities;

      if (trip != null) {
        // Compare only date parts
        final tripStart = DateTime(
          trip.startDate.year,
          trip.startDate.month,
          trip.startDate.day,
        );
        final tripEnd = trip.endDate != null
            ? DateTime(
                trip.endDate!.year,
                trip.endDate!.month,
                trip.endDate!.day,
              )
            : null;
        final expenseStart = DateTime(
          _startDate.year,
          _startDate.month,
          _startDate.day,
        );
        final expenseEnd = DateTime(
          _endDate.year,
          _endDate.month,
          _endDate.day,
        );

        // Validate start date
        if (expenseStart.isBefore(tripStart)) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Expense start date cannot be before trip start date (${DateFormat('dd MMM yyyy').format(trip.startDate)})',
              ),
              backgroundColor: Colors.redAccent,
            ),
          );
          return;
        }

        // Validate end date against trip end date (if trip has end date)
        if (tripEnd != null && expenseStart.isAfter(tripEnd)) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Expense start date cannot be after trip end date (${DateFormat('dd MMM yyyy').format(trip.endDate!)})',
              ),
              backgroundColor: Colors.redAccent,
            ),
          );
          return;
        }

        // Validate expense end date
        if (expenseEnd.isBefore(tripStart)) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Expense end date cannot be before trip start date (${DateFormat('dd MMM yyyy').format(trip.startDate)})',
              ),
              backgroundColor: Colors.redAccent,
            ),
          );
          return;
        }

        if (tripEnd != null && expenseEnd.isAfter(tripEnd)) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Expense end date cannot be after trip end date (${DateFormat('dd MMM yyyy').format(trip.endDate!)})',
              ),
              backgroundColor: Colors.redAccent,
            ),
          );
          return;
        }
      }

      // Store recognised cities in their canonical spelling.
      final cityName = _displayCity(_cityController.text) ?? '';
      final destinationName = _displayCity(_toCityController.text);

      // Ensure all bill paths are copied to persistent storage before saving
      final persistentBillPaths = await ImageUtils.copyToBillsDir(_billPaths);

      final expense = Expense(
        id: widget.expense?.id,
        tripId: widget.tripId,
        head: _selectedHead,
        subHead: _selectedSubHead,
        startDate: _startDate,
        endDate: _endDate,
        city: cityName,
        toCity: destinationName,
        pax: _showPaxField
            ? (int.tryParse(_paxController.text) ?? 1)
            : null,
        amount: double.tryParse(_amountController.text.trim()) ?? 0,
        billPaths: persistentBillPaths,
        notes: _notesController.text,
        createdAt: widget.expense?.createdAt ?? DateTime.now(),
        displayOrder: widget.expense?.displayOrder,
      );

      // Check for Duplicates
      final existingExpenses = await ref.read(
        expensesProvider(widget.tripId).future,
      );
      final isDuplicate = existingExpenses.any((e) {
        if (e.id == expense.id) return false; // Don't compare with self

        final sameHead = e.head == expense.head;
        final sameSubHead = e.subHead == expense.subHead;
        // Use tolerance for currency (avoid floating-point equality issues)
        final sameAmount = (e.amount - expense.amount).abs() < 0.01;

        final sameDate =
            e.startDate.year == expense.startDate.year &&
            e.startDate.month == expense.startDate.month &&
            e.startDate.day == expense.startDate.day;

        // Compare by canonical city so "New Delhi" and "Delhi (DEL)" match.
        final sameCity = IndianCityResolver.comparisonKey(e.city) ==
            IndianCityResolver.comparisonKey(expense.city);

        final sameToCity = IndianCityResolver.comparisonKey(e.toCity) ==
            IndianCityResolver.comparisonKey(expense.toCity);

        return sameHead &&
            sameSubHead &&
            sameAmount &&
            sameDate &&
            sameCity &&
            sameToCity;
      });

      if (isDuplicate && mounted) {
        final shouldProceed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Duplicate Expense?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'This expense matches an existing entry with the following details:',
                ),
                const Gap(12),
                _buildDuplicateDetailRow(
                  'Category',
                  '$_selectedHead${_selectedSubHead != null ? ' - $_selectedSubHead' : ''}',
                ),
                _buildDuplicateDetailRow(
                  'Amount',
                  '₹ ${_amountController.text}',
                ),
                _buildDuplicateDetailRow(
                  'Date',
                  DateFormat('dd MMM yyyy').format(_startDate),
                ),
                _buildDuplicateDetailRow(
                  'Location',
                  '$cityName${destinationName != null ? ' -> $destinationName' : ''}',
                ),
                const Gap(16),
                const Text('Do you still want to add this?'),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Add Anyway'),
              ),
            ],
          ),
        );

        if (shouldProceed != true) return;
      }

      try {
        if (widget.expense == null) {
          await ref
              .read(expensesProvider(widget.tripId).notifier)
              .addExpense(expense);
        } else {
          await ref
              .read(expensesProvider(widget.tripId).notifier)
              .updateExpense(expense);
        }

        // Update trip cities if new
        final tripsAsync = ref.read(tripListProvider);
        tripsAsync.whenData((trips) async {
          final trip = trips.where((t) => t.id == widget.tripId).firstOrNull;
          if (trip == null) return;

          final List<String> newCities = [
            if (cityName.isNotEmpty) cityName,
            if (destinationName != null && destinationName.isNotEmpty)
              destinationName,
          ];

          final currentCities = List<String>.from(trip.cities);
          bool modified = false;

          for (final city in newCities) {
            if (!currentCities.any(
              (c) => c.toLowerCase() == city.toLowerCase(),
            )) {
              currentCities.add(city);
              modified = true;
            }
          }

          if (modified) {
            final updatedTrip = trip.copyWith(
              cities: currentCities,
              lastModifiedAt: DateTime.now(),
            );
            await ref.read(tripListProvider.notifier).updateTrip(updatedTrip);
          }
        });

        if (mounted) {
          _allowPop = true;
          Navigator.pop(context, expense);
        }
      } catch (e) {
        if (mounted) {
          ErrorHandler.showError(context, e);
        }
      }
    }
  }

  Widget _buildEvidenceList() {
    return Column(
      children: [
        if (_billPaths.isNotEmpty)
          SizedBox(
            height: 120,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _billPaths.length + 1,
              itemBuilder: (context, index) {
                if (index == _billPaths.length) {
                  return _buildAddMoreEvidence();
                }
                return _buildEvidenceThumbnail(index);
              },
            ),
          )
        else
          GestureDetector(
            onTap: () => _pickImage(context),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 32),
              decoration: AppDesign.cardDecoration(
                context: context,
                borderRadius: AppDesign.buttonBorderRadius,
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.add_photo_alternate_outlined,
                    size: 40,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const Gap(8),
                  Text(
                    'Add Evidence (Images or PDF)',
                    style: AppTextStyles.bodyMediumOf(context).copyWith(
                      color: AppDesign.textTertiaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildEvidenceThumbnail(int index) {
    final path = _billPaths[index];
    final isPdf = path.toLowerCase().endsWith('.pdf');

    return Container(
      width: 100,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
        border: Border.all(color: AppDesign.borderOf(context)),
      ),
      child: Stack(
        children: [
          Semantics(
            button: true,
            label: 'Bill ${isPdf ? 'PDF' : 'image'} ${index + 1} of ${_billPaths.length}. Tap to view',
            excludeSemantics: true,
            child: GestureDetector(
            onTap: () => _viewFullImage(path, index),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: isPdf
                  ? Container(
                      width: 100,
                      height: 120,
                      color: AppDesign.error.withValues(alpha: 0.1),
                      child: Center(
                        child: Icon(
                          Icons.picture_as_pdf,
                          size: 32,
                          color: AppDesign.error,
                        ),
                      ),
                    )
                  : _isBillFileMissing(path)
                      ? Container(
                          width: 100,
                          height: 120,
                          color: AppDesign.surfaceElevatedOf(context),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.broken_image, size: 32, color: AppDesign.textTertiaryOf(context)),
                              const Gap(4),
                              Text(
                                'No longer available',
                                style: AppTextStyles.bodySmallOf(context).copyWith(fontSize: 10),
                              ),
                            ],
                          ),
                        )
                      : Image(
                          image: _getImageProvider(path),
                          width: 100,
                          height: 120,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              width: 100,
                              height: 120,
                              color: AppDesign.surfaceElevatedOf(context),
                              child: Icon(Icons.broken_image, size: 32, color: AppDesign.textTertiaryOf(context)),
                            );
                          },
                        ),
            ),
          ),
          ),
          // 48 dp touch area around the small red badge.
          Positioned(
            top: 0,
            right: 0,
            child: Semantics(
              button: true,
              label: 'Remove bill ${index + 1} of ${_billPaths.length}',
              excludeSemantics: true,
              child: InkResponse(
                onTap: () => setState(() => _billPaths.removeAt(index)),
                radius: 24,
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Align(
                    alignment: Alignment.topRight,
                    child: Container(
                      margin: const EdgeInsets.all(4),
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close, size: 14, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _viewFullImage(String path, int initialIndex) {
    final imagePaths = _billPaths.where((p) => !p.toLowerCase().endsWith('.pdf')).toList();
    
    // If clicking on a PDF or no images, show simple dialog
    if (path.toLowerCase().endsWith('.pdf') || imagePaths.isEmpty) {
      showDialog(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          child: Stack(
            children: [
              Center(
                child: path.toLowerCase().endsWith('.pdf')
                    ? Container(
                        padding: EdgeInsets.all(
                            AppDesign.screenHorizontalPadding * 2),
                        decoration: BoxDecoration(
                          color: AppDesign.surfaceElevatedOf(context),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppDesign.borderOf(context)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.picture_as_pdf,
                              size: 64,
                              color: AppDesign.error,
                            ),
                            const Gap(16),
                            Text(
                              'PDF Document',
                              style: AppTextStyles.bodyLargeOf(context).copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Gap(8),
                            Text(
                              path.split(RegExp(r'[/\\]')).last,
                              style: AppTextStyles.bodySmallOf(context),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      )
                    : Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: AppDesign.surfaceElevatedOf(context),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppDesign.borderOf(context)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.broken_image, size: 64, color: AppDesign.textTertiaryOf(context)),
                            const Gap(12),
                            Text(
                              'Image no longer available',
                              style: AppTextStyles.bodyMediumOf(context),
                            ),
                          ],
                        ),
                      ),
              ),
              Positioned(
                top: MediaQuery.of(context).padding.top + 8,
                right: 16,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.5),
                  shape: const CircleBorder(),
                  child: IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 24),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      return;
    }

    // Find the index in the image paths list
    final imageIndex = imagePaths.indexWhere((p) => p == path);
    final startIndex = imageIndex >= 0 ? imageIndex : 0;

    showDialog(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => ImageViewerDialog(
        imagePaths: imagePaths,
        initialIndex: startIndex,
        getImageProvider: _getImageProvider,
        isBillFileMissing: _isBillFileMissing,
      ),
    );
  }

  Widget _buildAddMoreEvidence() {
    final primaryColor = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      label: 'Add more evidence',
      excludeSemantics: true,
      child: GestureDetector(
      onTap: () => _pickImage(context),
      child: Container(
        width: 100,
        height: 120,
        decoration: BoxDecoration(
          color: primaryColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: primaryColor.withValues(alpha: 0.25)),
        ),
        child: Icon(Icons.add_a_photo_outlined, color: primaryColor),
      ),
    ),
    );
  }

  Future<void> _pickImage(BuildContext context) async {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Gap(12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppDesign.borderOf(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Gap(12),
            Text(
              'Add Evidence',
              style: AppTextStyles.headline2Of(context).copyWith(
                fontSize: 18,
              ),
            ),
            const Gap(16),
            _buildPickerOption(
              icon: Icons.document_scanner_outlined,
              label: 'Smart Scan (Camera or Gallery)',
              onTap: () async {
                final cameraGranted = await PermissionUtils.requestCamera(context);
                if (!cameraGranted || !context.mounted) return;
                final galleryGranted = await PermissionUtils.requestGallery(context);
                if (!galleryGranted || !ctx.mounted) return;
                Navigator.pop(ctx);
                if (!context.mounted) return;
                final paths = await ImageUtils.scanDocument(context);
                if (paths.isNotEmpty && mounted) {
                  setState(() => _billPaths.addAll(paths));
                }
              },
            ),
            _buildPickerOption(
              icon: Icons.picture_as_pdf_outlined,
              label: 'Upload PDF Document',
              onTap: () async {
                final granted = await PermissionUtils.requestStorageForFiles(context);
                if (!granted || !ctx.mounted) return;
                Navigator.pop(ctx);
                final pdfPath = await ImageUtils.pickPdfFile();
                if (pdfPath == null || !mounted) return;
                // Each page becomes an image; large PDFs ask first (page limit).
                final paths = await PdfImport.toImages(this.context, [pdfPath]);
                if (paths != null && paths.isNotEmpty && mounted) {
                  setState(() => _billPaths.addAll(paths));
                }
              },
            ),
            const Gap(20),
          ],
        ),
      ),
    );
  }

  Widget _buildPickerOption({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: primaryColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppDesign.smallBorderRadius + 2),
        ),
        child: Icon(icon, color: primaryColor),
      ),
      title: Text(
        label,
        style: AppTextStyles.bodyMediumOf(context),
      ),
      onTap: onTap,
    );
  }

  bool _isBillFileMissing(String path) =>
      !kIsWeb && path.isNotEmpty && !path.startsWith('http') && !File(path).existsSync();

  ImageProvider _getImageProvider(String path) {
    if (kIsWeb) {
      return NetworkImage(path);
    }
    return FileImage(File(path));
  }

  Widget _buildDuplicateDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              '$label:',
              style: AppTextStyles.bodyMediumOf(context).copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: AppDesign.textTertiaryOf(context),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTextStyles.bodyMediumOf(context).copyWith(
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
