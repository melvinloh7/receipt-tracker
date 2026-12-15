import 'package:flutter/material.dart';

import '../ui/theme.dart';

/// The app's date picker: a calendar with the full date (year included) on
/// top, and a Today button that jumps to and selects today.
/// Reaches back to 2000, or further if the receipt's date is older, so an
/// odd year (a typo) can still be opened and fixed.
Future<DateTime?> pickDate(BuildContext context, DateTime? initial) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  var first = DateTime(2000);
  if (initial != null && initial.isBefore(first)) first = DateTime(initial.year);
  var last = DateTime(now.year + 1, 12, 31);
  if (initial != null && initial.isAfter(last)) last = DateTime(initial.year, 12, 31);
  return showDialog<DateTime>(
    context: context,
    builder: (context) => _DatePickerDialog(
      initial: initial == null ? today : DateTime(initial.year, initial.month, initial.day),
      today: today,
      first: first,
      last: last,
    ),
  );
}

class _DatePickerDialog extends StatefulWidget {
  const _DatePickerDialog({required this.initial, required this.today, required this.first, required this.last});
  final DateTime initial, today, first, last;

  @override
  State<_DatePickerDialog> createState() => _DatePickerDialogState();
}

class _DatePickerDialogState extends State<_DatePickerDialog> {
  late DateTime _selected = widget.initial;

  /// Changing the key rebuilds the calendar on the selected month.
  int _jump = 0;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final otherYear = _selected.year != widget.today.year;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Date', style: TextStyle(fontSize: 13, color: c.muted)),
            const SizedBox(height: 4),
            Text(formatLongDate(_selected), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w500)),
            if (otherYear)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Not this year: check the year is right',
                    style: TextStyle(fontSize: 12, color: c.reviewInk, fontWeight: FontWeight.w500)),
              ),
          ]),
        ),
        CalendarDatePicker(
          key: ValueKey(_jump),
          initialDate: _selected,
          currentDate: widget.today,
          firstDate: widget.first,
          lastDate: widget.last,
          onDateChanged: (d) => setState(() => _selected = d),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Row(children: [
            TextButton.icon(
              onPressed: () => setState(() {
                _selected = widget.today;
                _jump++;
              }),
              icon: const Icon(Icons.today_outlined, size: 18),
              label: const Text('Today'),
            ),
            const Spacer(),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(context, _selected), child: const Text('OK')),
          ]),
        ),
      ]),
    );
  }
}
