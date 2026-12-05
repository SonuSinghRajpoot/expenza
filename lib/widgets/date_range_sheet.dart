import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';

import '../core/theme/app_design.dart';
import '../core/theme/app_text_styles.dart';

/// Date-range picker as a bottom sheet with Cancel / Save at the bottom,
/// within thumb reach (Android's full-screen range picker puts Save at the
/// top). Tap a start day, then an end day; tapping one day and saving picks
/// a single day. Returns null if cancelled.
Future<DateTimeRange?> showDateRangeSheet(
  BuildContext context, {
  required DateTime firstDate,
  required DateTime lastDate,
  DateTimeRange? initialRange,
  String title = 'Select dates',
}) {
  return showModalBottomSheet<DateTimeRange>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.85,
      child: DateRangeSheet(
        firstDate: firstDate,
        lastDate: lastDate,
        initialRange: initialRange,
        title: title,
      ),
    ),
  );
}

class DateRangeSheet extends StatefulWidget {
  final DateTime firstDate;
  final DateTime lastDate;
  final DateTimeRange? initialRange;
  final String title;

  const DateRangeSheet({
    super.key,
    required this.firstDate,
    required this.lastDate,
    this.initialRange,
    this.title = 'Select dates',
  });

  @override
  State<DateRangeSheet> createState() => _DateRangeSheetState();
}

class _DateRangeSheetState extends State<DateRangeSheet> {
  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  late final DateTime _first = _day(widget.firstDate);
  late final DateTime _last = _day(widget.lastDate);
  DateTime? _start;
  DateTime? _end;
  final _centerKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    final r = widget.initialRange;
    if (r != null) {
      _start = _clamp(_day(r.start));
      _end = _clamp(_day(r.end));
      if (_end!.isBefore(_start!)) _end = _start;
    }
  }

  DateTime _clamp(DateTime d) =>
      d.isBefore(_first) ? _first : (d.isAfter(_last) ? _last : d);

  void _onTap(DateTime day) {
    setState(() {
      if (_start == null || _end != null) {
        _start = day;
        _end = null;
      } else if (day.isBefore(_start!)) {
        _start = day;
      } else {
        _end = day;
      }
    });
  }

  String get _summary {
    final f = DateFormat('EEE, d MMM yyyy');
    if (_start == null) return 'Tap a start date';
    if (_end == null) return '${f.format(_start!)}  →  tap an end date';
    final days = _end!.difference(_start!).inDays + 1;
    return '${f.format(_start!)}  →  ${f.format(_end!)}  ·  '
        '${days == 1 ? '1 day' : '$days days'}';
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final firstWeekday = localizations.firstDayOfWeekIndex; // 0 = Sunday
    final weekdays = List.generate(
      7,
      (i) => localizations.narrowWeekdays[(firstWeekday + i) % 7],
    );

    final anchor = _start ?? _clamp(_day(DateTime.now()));
    final anchorMonth = DateTime(anchor.year, anchor.month);
    final firstMonth = DateTime(_first.year, _first.month);
    final lastMonth = DateTime(_last.year, _last.month);
    int monthsBetween(DateTime a, DateTime b) =>
        (b.year - a.year) * 12 + b.month - a.month;
    final before = monthsBetween(firstMonth, anchorMonth);
    final after = monthsBetween(anchorMonth, lastMonth);

    Widget month(int offset) => _MonthGrid(
          month: DateTime(anchorMonth.year, anchorMonth.month + offset),
          first: _first,
          last: _last,
          start: _start,
          end: _end,
          firstWeekday: firstWeekday,
          onTap: _onTap,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title,
                  style: AppTextStyles.headline2Of(context).copyWith(fontSize: 18)),
              const Gap(4),
              Text(_summary, style: AppTextStyles.bodyMediumOf(context)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (final w in weekdays)
                Expanded(
                  child: Center(
                    child: Text(w, style: AppTextStyles.captionOf(context)),
                  ),
                ),
            ],
          ),
        ),
        const Divider(height: 12),
        Expanded(
          child: CustomScrollView(
            center: _centerKey,
            slivers: [
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, i) => month(-(i + 1)),
                  childCount: before < 0 ? 0 : before,
                ),
              ),
              SliverList(
                key: _centerKey,
                delegate: SliverChildBuilderDelegate(
                  (context, i) => month(i),
                  childCount: after < 0 ? 1 : after + 1,
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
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
                    onPressed: _start == null
                        ? null
                        : () => Navigator.pop(
                              context,
                              DateTimeRange(start: _start!, end: _end ?? _start!),
                            ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                      ),
                    ),
                    child: const Text('Save', style: TextStyle(fontSize: 16)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MonthGrid extends StatelessWidget {
  final DateTime month;
  final DateTime first;
  final DateTime last;
  final DateTime? start;
  final DateTime? end;
  final int firstWeekday;
  final ValueChanged<DateTime> onTap;

  const _MonthGrid({
    required this.month,
    required this.first,
    required this.last,
    required this.start,
    required this.end,
    required this.firstWeekday,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    // DateTime.weekday: Monday = 1 … Sunday = 7; firstWeekday: Sunday = 0.
    final leading = (DateTime(month.year, month.month, 1).weekday % 7 - firstWeekday + 7) % 7;
    final cells = leading + daysInMonth;
    final rows = (cells / 7).ceil();
    final rangeEnd = end ?? start;

    Widget cell(int index) {
      final dayNumber = index - leading + 1;
      if (dayNumber < 1 || dayNumber > daysInMonth) return const SizedBox.shrink();
      final day = DateTime(month.year, month.month, dayNumber);
      final enabled = !day.isBefore(first) && !day.isAfter(last);
      final isStart = start != null && day == start;
      final isEnd = rangeEnd != null && day == rangeEnd;
      final inRange = start != null &&
          rangeEnd != null &&
          !day.isBefore(start!) &&
          !day.isAfter(rangeEnd);
      final isEdge = isStart || isEnd;

      return Semantics(
        button: enabled,
        selected: inRange,
        label: DateFormat('EEEE, d MMMM yyyy').format(day),
        excludeSemantics: true,
        child: InkWell(
          onTap: enabled ? () => onTap(day) : null,
          customBorder: const CircleBorder(),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Band joining the start and end days: left half unless this is
              // the start day, right half unless this is the end day.
              if (inRange && start != rangeEnd)
                Positioned.fill(
                  top: 4,
                  bottom: 4,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ColoredBox(
                          color: isStart
                              ? Colors.transparent
                              : scheme.primary.withValues(alpha: 0.22),
                        ),
                      ),
                      Expanded(
                        child: ColoredBox(
                          color: isEnd
                              ? Colors.transparent
                              : scheme.primary.withValues(alpha: 0.22),
                        ),
                      ),
                    ],
                  ),
                ),
              Center(
                child: Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: isEdge
                    ? BoxDecoration(color: scheme.primary, shape: BoxShape.circle)
                    : null,
                child: Text(
                  '$dayNumber',
                  style: TextStyle(
                    color: !enabled
                        ? AppDesign.textTertiaryOf(context).withValues(alpha: 0.5)
                        : (isEdge ? scheme.onPrimary : null),
                    fontWeight: isEdge ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 8),
            child: Text(
              DateFormat('MMMM yyyy').format(month),
              style: AppTextStyles.bodyLargeOf(context).copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (var r = 0; r < rows; r++)
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  for (var c = 0; c < 7; c++) Expanded(child: cell(r * 7 + c)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
