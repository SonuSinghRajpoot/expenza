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
import '../../core/constants/expense_icons.dart';
import 'widgets/image_viewer_dialog.dart';

class ExpenseFormScreen extends ConsumerStatefulWidget {
  final int tripId;
  final Expense? expense;
  final String? initialHead;
  final String? initialSubHead;
  final Map<String, dynamic>? initialData;

  /// Bills shared into the app for an existing [expense]: shown in its
  /// Evidence, kept only if the user taps Save, deleted otherwise.
  final List<String> addedBillPaths;

  const ExpenseFormScreen({
    super.key,
    required this.tripId,
    this.expense,
    this.initialHead,
    this.initialSubHead,
    this.initialData,
    this.addedBillPaths = const [],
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
  bool _addedBillsSaved = false;

  /// Shows the end date (date range) for expenses spanning several days.
  /// Accommodation always has a check-in / check-out range.
  bool _isMultiDay = false;
  bool get _showEndDate => _isMultiDay || _selectedHead == 'Accommodation';

  static final NumberFormat _inrFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  /// The amount field gets the keyboard straight away for a new manual
  /// expense; AI-scanned and edited expenses already have one.
  bool get _autofocusAmount =>
      widget.expense == null &&
      widget.initialData?['autoAnalyze'] != true &&
      widget.initialData?['aiResult'] == null;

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
      _billPaths = [...widget.expense!.billPaths, ...widget.addedBillPaths];
      _isMultiDay = !_isSameDay(_startDate, _endDate);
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
    _isMultiDay = !_isSameDay(_startDate, _endDate);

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

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Selecting a head resets the sub-head and makes sure Pax has a value.
  void _selectHead(String head) {
    setState(() {
      _selectedHead = head;
      _selectedSubHead = null;
      if (_showPaxField) {
        final n = int.tryParse(_paxController.text);
        if (n == null || n < 1) _paxController.text = '1';
      }
    });
    _refreshRemark();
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
    // Shared bills that were not saved are removed from the phone.
    if (!_addedBillsSaved && widget.addedBillPaths.isNotEmpty) {
      for (final path in widget.addedBillPaths) {
        try {
          final file = File(path);
          if (file.existsSync()) file.deleteSync();
        } catch (_) {}
      }
    }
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
      data: (trips) => trips.firstWhereOrNull((t) => t.id == widget.tripId),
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
                if (widget.addedBillPaths.isNotEmpty) ...[
                  _buildAddedBillsNotice(),
                  const Gap(20),
                ],
                _buildSectionHeader('Amount'),
                _buildAmountField(),
                const Gap(24),
                _buildSectionHeader('Category'),
                _buildCategorySection(),
                if (_showPaxField) ...[
                  const Gap(16),
                  _buildPaxStepper(),
                ],
                const Gap(24),
                _buildSectionHeader('When & where'),
                _buildDateSection(),
                const Gap(16),
                if (_selectedHead == 'Travel') ...[
                  _buildCityDropdown(tripCities, true),
                  const Gap(16),
                  _buildCityDropdown(tripCities, false),
                ] else
                  _buildCityDropdown(tripCities, true),
                const Gap(24),
                _buildSectionHeader('Notes'),
                TextFormField(
                  controller: _notesController,
                  decoration: _inputDecoration('Notes (optional)').copyWith(
                    helperText: _remarkIsAuto
                        ? 'Filled automatically from the details above'
                        : null,
                  ),
                  maxLines: 2,
                  textInputAction: TextInputAction.done,
                ),
                const Gap(24),
                _buildSectionHeader('Evidence'),
                _buildEvidenceSection(),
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
              height: 52,
              child: Row(
                children: [
                  // Secondary action: same as ✕ / Back (asks before
                  // discarding changes).
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.maybePop(context),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                        ),
                      ),
                      child: const Text('Cancel', style: TextStyle(fontSize: 16)),
                    ),
                  ),
                  const Gap(12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _saveExpense,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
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
                ],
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
      textInputAction: TextInputAction.done,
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

  /// Large amount at the top, with the value shown in Indian format.
  Widget _buildAmountField() {
    final amount = double.tryParse(_amountController.text.trim());
    final bigStyle = AppTextStyles.headline1Of(context).copyWith(
      fontSize: 32,
      fontWeight: FontWeight.w700,
    );
    return TextFormField(
      controller: _amountController,
      autofocus: _autofocusAmount,
      style: bigStyle,
      decoration: _inputDecoration('Amount').copyWith(
        prefixText: '₹ ',
        prefixStyle: bigStyle,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        helperText: amount != null && amount > 0
            ? _inrFormat.format(amount)
            : 'Total paid, after any discounts',
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.done,
      inputFormatters: [_amountFormatter],
      onChanged: (_) => setState(() {}), // refresh the formatted helper
      validator: (val) {
        final text = val?.trim() ?? '';
        if (text.isEmpty) return 'Required';
        final value = double.tryParse(text);
        if (value == null) return 'Enter a valid amount';
        if (value <= 0) return 'Amount must be more than 0';
        return null;
      },
    );
  }

  /// Head and sub-head as chips with their icons; all options visible.
  Widget _buildCategorySection() {
    final subHeads = ExpenseConstants.subHeads[_selectedHead] ?? const <String>[];
    final primary = Theme.of(context).colorScheme.primary;

    Widget chip({
      required String label,
      required IconData icon,
      required bool selected,
      required VoidCallback onSelected,
    }) {
      // Selected: solid primary with white icon and label, so the icon never
      // blends into the chip background.
      final onPrimary = Theme.of(context).colorScheme.onPrimary;
      return ChoiceChip(
        avatar: Icon(icon, size: 18, color: selected ? onPrimary : null),
        label: Text(label),
        labelStyle: selected
            ? TextStyle(color: onPrimary, fontWeight: FontWeight.w600)
            : null,
        selectedColor: primary,
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => onSelected(),
      );
    }

    return FormField<String>(
      key: ValueKey('category_$_selectedHead'),
      validator: (_) =>
          subHeads.isNotEmpty && _selectedSubHead == null ? 'Choose a sub-head' : null,
      builder: (state) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final head in ExpenseConstants.heads)
                chip(
                  label: head,
                  icon: getExpenseIcon(head, null),
                  selected: head == _selectedHead,
                  onSelected: () {
                    if (head != _selectedHead) _selectHead(head);
                  },
                ),
            ],
          ),
          if (subHeads.isNotEmpty) ...[
            const Gap(16),
            Text('Sub-head', style: AppTextStyles.captionOf(context)),
            const Gap(8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final sub in subHeads)
                  chip(
                    label: sub,
                    icon: getExpenseIcon(_selectedHead, sub),
                    selected: sub == _selectedSubHead,
                    onSelected: () {
                      setState(() => _selectedSubHead = sub);
                      _refreshRemark();
                      state.validate();
                    },
                  ),
              ],
            ),
          ],
          if (state.hasError)
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 4),
              child: Text(
                state.errorText!,
                style: AppTextStyles.bodySmallOf(context).copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// One date, or a date range for multi-day expenses (always for
  /// Accommodation: check-in to check-out).
  Widget _buildDateSection() {
    final format = DateFormat('EEE, d MMM yyyy');
    final isStay = _selectedHead == 'Accommodation';
    final days = _endDate.difference(_startDate).inDays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_showEndDate)
          _buildDatePicker(
            label: isStay ? 'Check-in → Check-out' : 'Dates',
            text: '${format.format(_startDate)}  →  ${format.format(_endDate)}',
            helper: isStay
                ? (days == 1 ? '1 night' : '$days nights')
                : (days + 1 == 1 ? '1 day' : '${days + 1} days'),
            onTap: _pickDateRange,
          )
        else
          _buildDatePicker(
            label: 'Date',
            text: format.format(_startDate),
            onTap: _pickSingleDate,
          ),
        if (!isStay)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Spans multiple days',
              style: AppTextStyles.bodyMediumOf(context),
            ),
            value: _isMultiDay,
            onChanged: (value) => setState(() {
              _isMultiDay = value;
              if (!value) _endDate = _startDate;
            }),
          ),
      ],
    );
  }

  Widget _buildDatePicker({
    required String label,
    required String text,
    String? helper,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
      child: InputDecorator(
        decoration: _inputDecoration(label).copyWith(
          helperText: helper,
          suffixIcon: const Icon(Icons.calendar_month_outlined),
        ),
        child: Text(text, style: AppTextStyles.bodyLargeOf(context)),
      ),
    );
  }

  /// Tells the user the shared bills are added but not yet saved.
  Widget _buildAddedBillsNotice() {
    final primary = Theme.of(context).colorScheme.primary;
    final count = widget.addedBillPaths.length;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
        border: Border.all(color: primary.withValues(alpha: 0.30)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.attach_file_rounded, color: primary, size: 20),
          const Gap(10),
          Expanded(
            child: Text(
              '$count shared ${count == 1 ? 'bill was' : 'bills were'} added to '
              'Evidence below. Tap Save Expense to keep '
              '${count == 1 ? 'it' : 'them'}, or \u2715 to cancel if this '
              'is the wrong expense (or tap Cancel).',
              style: AppTextStyles.bodyMediumOf(context),
            ),
          ),
        ],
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

  /// Dates the pickers allow: the trip's dates, date-only.
  (DateTime, DateTime) _dateBounds(Trip? trip) {
    DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
    final first = trip != null ? day(trip.startDate) : DateTime(2020);
    var last = trip?.endDate != null
        ? day(trip!.endDate!)
        : day(DateTime.now().add(const Duration(days: 730)));
    if (last.isBefore(first)) last = first;
    return (first, last);
  }

  static DateTime _clampDay(DateTime d, DateTime first, DateTime last) {
    final day = DateTime(d.year, d.month, d.day);
    if (day.isBefore(first)) return first;
    if (day.isAfter(last)) return last;
    return day;
  }

  /// Android's standard date picker (calendar, or type the date).
  Future<void> _pickSingleDate() async {
    final trip = await _loadTrip();
    if (!mounted) return;
    final (first, last) = _dateBounds(trip);
    final picked = await showDatePicker(
      context: context,
      initialDate: _clampDay(_startDate, first, last),
      firstDate: first,
      lastDate: last,
      helpText: 'Expense date',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _startDate = picked;
      _endDate = picked;
    });
  }

  /// Android's standard date-range picker for multi-day expenses.
  Future<void> _pickDateRange() async {
    final trip = await _loadTrip();
    if (!mounted) return;
    final (first, last) = _dateBounds(trip);
    final start = _clampDay(_startDate, first, last);
    var end = _clampDay(_endDate, first, last);
    if (end.isBefore(start)) end = start;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDateRange: DateTimeRange(start: start, end: end),
      helpText: _selectedHead == 'Accommodation'
          ? 'Check-in and check-out'
          : 'Expense dates',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _startDate = picked.start;
      _endDate = picked.end;
    });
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
    if (!_showEndDate) _endDate = _startDate;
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
          _addedBillsSaved = true;
          Navigator.pop(context, expense);
        }
      } catch (e) {
        if (mounted) {
          ErrorHandler.showError(context, e);
        }
      }
    }
  }

  /// Bill images in a scrolling strip, with Scan / Gallery / PDF buttons.
  Widget _buildEvidenceSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_billPaths.isNotEmpty) ...[
          SizedBox(
            height: 168,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _billPaths.length,
              separatorBuilder: (_, _) => const Gap(12),
              itemBuilder: (context, index) => _buildEvidenceThumbnail(index),
            ),
          ),
          const Gap(12),
        ] else ...[
          Text(
            'Add a photo or PDF of the bill.',
            style: AppTextStyles.bodyMediumOf(context).copyWith(
              color: AppDesign.textTertiaryOf(context),
            ),
          ),
          const Gap(8),
        ],
        Row(
          children: [
            Expanded(
              child: _evidenceButton(
                Icons.document_scanner_outlined,
                'Scan',
                _addFromScan,
              ),
            ),
            const Gap(8),
            Expanded(
              child: _evidenceButton(
                Icons.photo_library_outlined,
                'Gallery',
                _addFromGallery,
              ),
            ),
            const Gap(8),
            Expanded(
              child: _evidenceButton(
                Icons.picture_as_pdf_outlined,
                'PDF',
                _addFromPdf,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _evidenceButton(IconData icon, String label, VoidCallback onPressed) {
    // Same primary colour family as the selected category chips (the theme's
    // default tonal colour is the secondary colour, which looked different).
    final primary = Theme.of(context).colorScheme.primary;
    return FilledButton.tonalIcon(
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: primary.withValues(alpha: 0.12),
        foregroundColor: primary,
        minimumSize: const Size.fromHeight(48),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
        ),
      ),
    );
  }

  /// Document scanner (camera, or import from gallery with cropping).
  Future<void> _addFromScan() async {
    final cameraGranted = await PermissionUtils.requestCamera(context);
    if (!cameraGranted || !mounted) return;
    final galleryGranted = await PermissionUtils.requestGallery(context);
    if (!galleryGranted || !mounted) return;
    final paths = await ImageUtils.scanDocument(context);
    if (paths.isNotEmpty && mounted) setState(() => _billPaths.addAll(paths));
  }

  Future<void> _addFromGallery() async {
    final granted = await PermissionUtils.requestGallery(context);
    if (!granted || !mounted) return;
    final paths = await ImageUtils.pickMultipleImagesFromGallery();
    if (paths.isNotEmpty && mounted) setState(() => _billPaths.addAll(paths));
  }

  /// Each PDF page becomes an image; large PDFs ask first (page limit).
  Future<void> _addFromPdf() async {
    final granted = await PermissionUtils.requestStorageForFiles(context);
    if (!granted || !mounted) return;
    final pdfPath = await ImageUtils.pickPdfFile();
    if (pdfPath == null || !mounted) return;
    final paths = await PdfImport.toImages(context, [pdfPath]);
    if (paths != null && paths.isNotEmpty && mounted) {
      setState(() => _billPaths.addAll(paths));
    }
  }

  Widget _buildEvidenceThumbnail(int index) {
    final path = _billPaths[index];
    final isPdf = path.toLowerCase().endsWith('.pdf');

    return Container(
      width: 128,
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
                      width: 128,
                      height: 168,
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
                          width: 128,
                          height: 168,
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
                          width: 128,
                          height: 168,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              width: 128,
                              height: 168,
                              color: AppDesign.surfaceElevatedOf(context),
                              child: Icon(Icons.broken_image, size: 32, color: AppDesign.textTertiaryOf(context)),
                            );
                          },
                        ),
            ),
          ),
          ),
          Positioned(
            left: 6,
            bottom: 6,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${index + 1}/${_billPaths.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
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
