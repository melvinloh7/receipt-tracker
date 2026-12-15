import 'package:flutter_test/flutter_test.dart';
import 'package:receipt_tracker/ui/theme.dart';

void main() {
  test('long-press time', () {
    expect(formatStamp(DateTime(2026, 12, 3, 14, 6)), '3 Dec 2026, 14:06');
  });

  test('day labels', () {
    final now = DateTime(2026, 12, 3, 10);
    expect(formatDay(DateTime(2026, 12, 3), now: now), 'Today');
    expect(formatDay(DateTime(2026, 12, 2), now: now), 'Yesterday');
    expect(formatDay(DateTime(2026, 11, 29), now: now), 'Sun, 29 Nov');
    expect(formatDay(DateTime(2025, 11, 29), now: now), '29 Nov 2025');
  });

  test('money', () {
    expect(money(2148.6), '2,148.60');
    expect(money(62.14), '62.14');
    expect(money(1234567), '1,234,567.00');
  });

  test('dates show the year when it is not this year', () {
    final now = DateTime(2026, 12, 15);
    expect(formatShortDate(DateTime(2026, 12, 14), now: now), 'Mon, 14 Dec');
    expect(formatShortDate(DateTime(2016, 12, 14), now: now), 'Wed, 14 Dec 2016');
    expect(formatLongDate(DateTime(2016, 12, 14)), 'Wed, 14 Dec 2016');
  });
}
