import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_design.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../models/trip.dart';
import '../../../providers/trip_provider.dart';
import '../../../widgets/date_range_sheet.dart';

/// Opens the New Trip / Edit Trip bottom sheet. Returns the saved trip, or
/// null if cancelled.
///
/// Cities are not entered here: the expense form offers every Indian city and
/// adds each expense's cities to the trip when it is saved.
Future<Trip?> showTripFormSheet(BuildContext context, {Trip? trip}) {
  return showModalBottomSheet<Trip>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => TripFormSheet(trip: trip),
  );
}

class TripFormSheet extends ConsumerStatefulWidget {
  final Trip? trip;
  const TripFormSheet({super.key, this.trip});

  @override
  ConsumerState<TripFormSheet> createState() => _TripFormSheetState();
}

class _TripFormSheetState extends ConsumerState<TripFormSheet> {
  static final DateFormat _format = DateFormat('EEE, d MMM yyyy');

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late DateTime _startDate;
  DateTime? _endDate;
  late bool _openEnded;
  bool _saving = false;
  String? _dateError;

  bool get _isEdit => widget.trip != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.trip?.name ?? '');
    final now = DateTime.now();
    _startDate = widget.trip?.startDate ?? DateTime(now.year, now.month, now.day);
    _endDate = widget.trip?.endDate;
    _openEnded = _isEdit && widget.trip!.endDate == null;
    if (!_isEdit) _endDate = _startDate;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  Future<void> _pickDates() async {
    final first = DateTime(2020);
    final last = DateTime(DateTime.now().year + 3, 12, 31);
    if (_openEnded) {
      final picked = await showDatePicker(
        context: context,
        initialDate: _startDate,
        firstDate: first,
        lastDate: last,
        helpText: 'Trip start date',
      );
      if (picked != null) {
        setState(() {
          _startDate = picked;
          _dateError = null;
        });
      }
      return;
    }
    final end = _endDate == null || _endDate!.isBefore(_startDate) ? _startDate : _endDate!;
    final picked = await showDateRangeSheet(
      context,
      firstDate: first,
      lastDate: last,
      initialRange: DateTimeRange(start: _startDate, end: end),
      title: 'Trip dates',
    );
    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
        _dateError = null;
      });
    }
  }

  /// When editing, existing expenses must still fall inside the trip dates,
  /// otherwise they could no longer be edited or exported correctly.
  Future<String?> _checkExpensesInRange() async {
    if (!_isEdit || widget.trip!.id == null) return null;
    final expenses = await ref.read(expensesProvider(widget.trip!.id!).future);
    final start = _day(_startDate);
    final end = _openEnded || _endDate == null ? null : _day(_endDate!);
    final outside = expenses.where((e) {
      final s = _day(e.startDate);
      final eEnd = _day(e.endDate);
      return s.isBefore(start) || (end != null && eEnd.isAfter(end));
    }).toList();
    if (outside.isEmpty) return null;
    final earliest = outside.map((e) => e.startDate).reduce((a, b) => a.isBefore(b) ? a : b);
    final latest = outside.map((e) => e.endDate).reduce((a, b) => a.isAfter(b) ? a : b);
    return '${outside.length} ${outside.length == 1 ? 'expense is' : 'expenses are'} '
        'outside these dates (${DateFormat('d MMM').format(earliest)} – '
        '${DateFormat('d MMM').format(latest)}). Choose dates that include '
        '${outside.length == 1 ? 'it' : 'them'}.';
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final rangeError = await _checkExpensesInRange();
      if (!mounted) return;
      if (rangeError != null) {
        setState(() => _dateError = rangeError);
        return;
      }
      final base = widget.trip ??
          Trip(
            name: '',
            cities: const [],
            startDate: _startDate,
            lastModifiedAt: DateTime.now(),
          );
      final trip = Trip(
        id: base.id,
        name: _nameController.text.trim(),
        projectName: base.projectName,
        cities: base.cities, // kept as is; filled from expenses
        startDate: _startDate,
        endDate: _openEnded ? null : (_endDate ?? _startDate),
        status: base.status,
        submittedAt: base.submittedAt,
        lastModifiedAt: DateTime.now(),
        isArchived: base.isArchived,
      );
      final notifier = ref.read(tripListProvider.notifier);
      if (_isEdit) {
        await notifier.updateTrip(trip);
      } else {
        await notifier.addTrip(trip);
      }
      if (mounted) Navigator.pop(context, trip);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final days = (_openEnded || _endDate == null)
        ? null
        : _day(_endDate!).difference(_day(_startDate)).inDays + 1;
    final datesText = _openEnded || _endDate == null
        ? 'From ${_format.format(_startDate)}'
        : '${_format.format(_startDate)}  →  ${_format.format(_endDate!)}';

    return Padding(
      // Keep the fields and buttons above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isEdit ? 'Edit Trip' : 'New Trip',
                style: AppTextStyles.headline2Of(context).copyWith(fontSize: 20),
              ),
              const Gap(20),
              TextFormField(
                controller: _nameController,
                autofocus: !_isEdit,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'Trip name',
                  hintText: 'e.g. Client meeting, Delhi',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                  ),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter a trip name' : null,
              ),
              const Gap(16),
              InkWell(
                onTap: _pickDates,
                borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Trip dates',
                    helperText: days == null
                        ? 'End date can be added later'
                        : (days == 1 ? '1 day' : '$days days'),
                    errorText: _dateError,
                    errorMaxLines: 3,
                    suffixIcon: const Icon(Icons.date_range_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                    ),
                  ),
                  child: Text(datesText, style: AppTextStyles.bodyLargeOf(context)),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'End date not decided yet',
                  style: AppTextStyles.bodyMediumOf(context),
                ),
                value: _openEnded,
                onChanged: (value) => setState(() {
                  _openEnded = value;
                  _dateError = null;
                  if (!value && (_endDate == null || _endDate!.isBefore(_startDate))) {
                    _endDate = _startDate;
                  }
                }),
              ),
              const Gap(16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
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
                      onPressed: _saving ? null : _save,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                        ),
                      ),
                      child: Text(
                        _isEdit ? 'Save Trip' : 'Create Trip',
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
