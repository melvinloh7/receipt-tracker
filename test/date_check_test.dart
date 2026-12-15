import 'package:flutter_test/flutter_test.dart';
import 'package:receipt_tracker/services/date_check.dart';

void main() {
  final snapped = DateTime(2026, 12, 7, 21, 30);

  test('12/06/2026 read as 12 June, snapped in December -> 6 December', () {
    final r = DateCheck.check(DateTime(2026, 6, 12), '12/06/2026', snapped);
    expect(r.swapped, isTrue);
    expect(r.date, DateTime(2026, 12, 6));
    expect(r.original, DateTime(2026, 6, 12));
  });

  test('a correct day-first reading is kept', () {
    final r = DateCheck.check(DateTime(2026, 12, 6), '06/12/2026', snapped);
    expect(r.swapped, isFalse);
    expect(r.date, DateTime(2026, 12, 6));
  });

  test('day above 12 is never ambiguous', () {
    final r = DateCheck.check(DateTime(2026, 11, 28), '28/11/2026', snapped);
    expect(r.swapped, isFalse);
  });

  test('month written as a word is left alone', () {
    final r = DateCheck.check(DateTime(2026, 6, 12), '12 Jun 2026', snapped);
    expect(r.swapped, isFalse);
  });

  test('year-first dates are left alone', () {
    final r = DateCheck.check(DateTime(2026, 6, 12), '2026-06-12', snapped);
    expect(r.swapped, isFalse);
  });

  test('a date in the future is swapped back', () {
    // Snapped 7 Dec; 2026-12-11 would be in the future, 11 Dec -> 12 Nov.
    final r = DateCheck.check(DateTime(2026, 12, 11), '11/12/26', DateTime(2026, 11, 13));
    expect(r.date, DateTime(2026, 11, 12));
  });

  test('an old receipt from the gallery keeps the nearer reading', () {
    // Added on 7 Dec; printed 03/04/2026: 3 Apr vs 4 Mar -> 3 Apr is nearer.
    final r = DateCheck.check(DateTime(2026, 4, 3), '03/04/2026', snapped);
    expect(r.swapped, isFalse);
  });

  test('no printed text: only a future date is fixed', () {
    expect(DateCheck.check(DateTime(2026, 6, 12), null, snapped).swapped, isFalse);
    expect(DateCheck.check(DateTime(2026, 12, 11), null, DateTime(2026, 11, 13)).date, DateTime(2026, 11, 12));
  });

  test('no date stays no date', () {
    expect(DateCheck.check(null, '12/06/2026', snapped).date, isNull);
  });

  test('a misread year 2020 becomes the snap year', () {
    final r = DateCheck.check(DateTime(2020, 12, 3), '03/12/20', DateTime(2026, 12, 3, 17));
    expect(r.swapped, isTrue);
    expect(r.date, DateTime(2026, 12, 3));
  });

  test('wrong year and swapped month together', () {
    // 07/12/20 read as 2020-12-07 is fine apart from the year.
    final r = DateCheck.check(DateTime(2020, 7, 12), '07/12/20', DateTime(2026, 12, 9, 10));
    expect(r.date, DateTime(2026, 12, 7));
  });

  test('last year is allowed (a December receipt snapped in January)', () {
    final r = DateCheck.check(DateTime(2026, 12, 28), '28/12/2026', DateTime(2027, 1, 3));
    expect(r.swapped, isFalse);
  });

  test('last year read for a receipt from yesterday becomes this year', () {
    final r = DateCheck.check(DateTime(2025, 12, 13), '13/12/25', DateTime(2026, 12, 14, 11));
    expect(r.date, DateTime(2026, 12, 13));
  });

  test('a receipt from last spring keeps last year', () {
    final r = DateCheck.check(DateTime(2025, 4, 20), '20/04/2025', DateTime(2026, 12, 14));
    expect(r.swapped, isFalse);
  });
}
