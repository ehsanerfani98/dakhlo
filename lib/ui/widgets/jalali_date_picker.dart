import 'package:flutter/material.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../../core/utils/persian_formatters.dart';
import '../../core/theme/app_theme.dart';

/// باز کردن دیالوگ انتخاب تاریخ شمسی
Future<Jalali?> showJalaliDatePicker(
  BuildContext context, {
  Jalali? initial,
  DateTime? firstDate,
  DateTime? lastDate,
}) {
  return showDialog<Jalali>(
    context: context,
    builder: (_) => JalaliDatePickerDialog(
      initial: initial ?? Jalali.now(),
      firstDate: firstDate,
      lastDate: lastDate,
    ),
  );
}

class JalaliDatePickerDialog extends StatefulWidget {
  final Jalali initial;
  final DateTime? firstDate;
  final DateTime? lastDate;

  const JalaliDatePickerDialog({
    super.key,
    required this.initial,
    this.firstDate,
    this.lastDate,
  });

  @override
  State<JalaliDatePickerDialog> createState() => _JalaliDatePickerDialogState();
}

class _JalaliDatePickerDialogState extends State<JalaliDatePickerDialog> {
  late Jalali _viewMonth; // همیشه روزِ آن ۱ است
  late Jalali? _selected;

  static const _weekdays = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];

  @override
  void initState() {
    super.initState();
    _viewMonth = Jalali(widget.initial.year, widget.initial.month, 1);
    _selected = widget.initial;
  }

  Jalali _shiftMonth(Jalali j, int delta) {
    var y = j.year;
    var m = j.month + delta;
    while (m > 12) {
      m -= 12;
      y += 1;
    }
    while (m < 1) {
      m += 12;
      y -= 1;
    }
    final monthLen = Jalali(y, m, 1).monthLength;
    final day = j.day > monthLen ? monthLen : j.day;
    return Jalali(y, m, day);
  }

  bool _isWithinLimits(Jalali j) {
    final dt = j.toDateTime();
    final first = widget.firstDate;
    final last = widget.lastDate;
    if (first != null && dt.isBefore(DateTime(first.year, first.month, first.day))) {
      return false;
    }
    if (last != null) {
      final lastEnd = DateTime(last.year, last.month, last.day, 23, 59, 59);
      if (dt.isAfter(lastEnd)) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final monthLen = _viewMonth.monthLength;
    final firstWeekday = _viewMonth.weekDay; // 1 = شنبه
    final leadingBlanks = firstWeekday - 1;
    final today = Jalali.now();

    final years = List<int>.generate(10, (i) => today.year - 7 + i);

    return AlertDialog(
      title: const Text('انتخاب تاریخ'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right),
                  tooltip: 'ماه قبل',
                  onPressed: () => setState(() {
                    _viewMonth = _shiftMonth(_viewMonth, -1);
                  }),
                ),
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: _viewMonth.month,
                      isExpanded: true,
                      items: List.generate(12, (i) {
                        final jm = Jalali(_viewMonth.year, i + 1, 1);
                        return DropdownMenuItem(
                          value: i + 1,
                          child: Text(jm.formatter.mN,
                              textAlign: TextAlign.center),
                        );
                      }),
                      onChanged: (m) => setState(() {
                        _viewMonth = Jalali(_viewMonth.year, m!, 1);
                      }),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: years.contains(_viewMonth.year)
                        ? _viewMonth.year
                        : null,
                    items: years
                        .map((y) => DropdownMenuItem(
                              value: y,
                              child: Text(PersianFormatters.toPersianDigits('$y')),
                            ))
                        .toList(),
                    hint: Text(PersianFormatters.toPersianDigits('${_viewMonth.year}')),
                    onChanged: (y) => setState(() {
                      _viewMonth = Jalali(y!, _viewMonth.month, 1);
                    }),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_left),
                  tooltip: 'ماه بعد',
                  onPressed: () => setState(() {
                    _viewMonth = _shiftMonth(_viewMonth, 1);
                  }),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: _weekdays
                  .map((d) => Expanded(
                        child: Center(
                          child: Text(
                            d,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 4),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                childAspectRatio: 1.05,
              ),
              itemCount: leadingBlanks + monthLen,
              itemBuilder: (_, index) {
                if (index < leadingBlanks) return const SizedBox();
                final day = index - leadingBlanks + 1;
                final j = Jalali(_viewMonth.year, _viewMonth.month, day);
                final isToday = today.year == j.year &&
                    today.month == j.month &&
                    today.day == j.day;
                final isSelected = _selected != null &&
                    _selected!.year == j.year &&
                    _selected!.month == j.month &&
                    _selected!.day == j.day;
                final enabled = _isWithinLimits(j);

                return Center(
                  child: InkWell(
                    onTap: enabled ? () => setState(() => _selected = j) : null,
                    borderRadius: BorderRadius.circular(24),
                    child: Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected ? AppTheme.primary : null,
                        shape: BoxShape.circle,
                        border: isToday && !isSelected
                            ? Border.all(color: AppTheme.primary, width: 1.2)
                            : null,
                      ),
                      child: Text(
                        PersianFormatters.toPersianDigits('$day'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              isSelected ? FontWeight.w800 : FontWeight.w500,
                          color: !enabled
                              ? AppTheme.textSecondary.withAlpha(90)
                              : isSelected
                                  ? Colors.white
                                  : AppTheme.textPrimary,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            setState(() {
              _viewMonth = Jalali(today.year, today.month, 1);
              _selected = today;
            });
          },
          child: const Text('امروز'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('انصراف'),
        ),
        FilledButton(
          onPressed: _selected == null
              ? null
              : () => Navigator.pop(context, _selected),
          child: const Text('تأیید'),
        ),
      ],
    );
  }
}
