/// A free, on-phone sanity check on the date the AI read from a receipt.
///
/// Numeric dates like 12/06/2026 can be read two ways. Singapore receipts are
/// usually day first, but the AI sometimes reads them month first. When both
/// readings are real dates, keep the one closest to when the receipt was
/// added to the app, since receipts are almost always snapped soon after
/// paying. Dates more than a day after the snap are treated as wrong.
///
/// Only applies when the receipt printed the date as numbers. Dates written
/// with a month name ("12 Jun 2026") or year first (2026-06-12) are
/// unambiguous and left alone.
class DateCheck {
  const DateCheck(this.date, {this.swapped = false, this.original});

  final DateTime? date;

  /// True when the date was changed from what the AI returned (day and
  /// month swapped, or an impossible year).
  final bool swapped;

  /// What the AI returned, when [swapped].
  final DateTime? original;

  static final _numeric = RegExp(r'(\d{1,4})\s*[/\-.]\s*(\d{1,2})\s*[/\-.]\s*(\d{2,4})');

  /// [printed] is the date exactly as the receipt shows it, if the AI gave it.
  static DateCheck check(DateTime? parsed, String? printed, DateTime snappedAt) {
    if (parsed == null) return const DateCheck(null);
    // A year two or more away from the snap (e.g. 2020 for "20" misread, or a
    // year ahead) can't be a fresh receipt: use the snap's year, or the year
    // before if that would be in the future.
    final yearsOff = snappedAt.year - parsed.year;
    // Last year, but the same day this year is within the past six weeks:
    // almost certainly a misread year (13/12/25 snapped on 14 Dec 2026).
    final thisYear = DateTime(snappedAt.year, parsed.month, parsed.day);
    final recent = !thisYear.isAfter(snappedAt.add(const Duration(days: 1))) &&
        snappedAt.difference(thisYear).inDays <= 42;
    if (yearsOff == 1 && recent) {
      final again = check(thisYear, printed, snappedAt);
      return DateCheck(again.date, swapped: true, original: parsed);
    }
    if (yearsOff >= 2 || yearsOff < 0) {
      var fixed = DateTime(snappedAt.year, parsed.month, parsed.day);
      final limit = DateTime(snappedAt.year, snappedAt.month, snappedAt.day).add(const Duration(days: 2));
      if (!fixed.isBefore(limit)) fixed = DateTime(snappedAt.year - 1, parsed.month, parsed.day);
      final again = check(fixed, printed, snappedAt);
      return DateCheck(again.date, swapped: true, original: parsed);
    }
    final d = parsed.day, m = parsed.month;
    // Only an issue when both numbers could be a month, and they differ.
    if (d > 12 || d == m) return DateCheck(parsed);

    final text = printed?.trim() ?? '';
    final match = _numeric.firstMatch(text);
    if (text.isNotEmpty) {
      // Month written as a word, or year first: not ambiguous.
      if (match == null || match.group(1)!.length >= 3) return DateCheck(parsed);
    }

    final swapped = DateTime(parsed.year, d, m);
    final limit = DateTime(snappedAt.year, snappedAt.month, snappedAt.day).add(const Duration(days: 2));
    bool future(DateTime x) => !x.isBefore(limit);
    int distance(DateTime x) => x.difference(snappedAt).inMinutes.abs();

    final DateTime pick;
    if (text.isEmpty) {
      // No printed text to go on: only fix a date that can't be right.
      pick = future(parsed) && !future(swapped) ? swapped : parsed;
    } else if (future(parsed) != future(swapped)) {
      pick = future(parsed) ? swapped : parsed;
    } else {
      pick = distance(swapped) < distance(parsed) ? swapped : parsed;
    }
    return pick == parsed ? DateCheck(parsed) : DateCheck(swapped, swapped: true, original: parsed);
  }
}
