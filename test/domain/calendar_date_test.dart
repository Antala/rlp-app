import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/calendar_date.dart';

void main() {
  test('formats as YYYY-MM-DD with zero padding', () {
    expect(CalendarDate(2026, 3, 7).toString(), '2026-03-07');
  });

  test('drops the time of day', () {
    final date = CalendarDate.fromDateTime(DateTime(2026, 12, 14, 23, 59, 58));
    expect(date.toString(), '2026-12-14');
  });

  test('parses its own format', () {
    expect(CalendarDate.parse('2026-12-14'), CalendarDate(2026, 12, 14));
  });

  test('rejects anything but a date', () {
    expect(() => CalendarDate.parse('2026-12-14T10:00:00'), throwsFormatException);
    expect(() => CalendarDate.parse('14/12/2026'), throwsFormatException);
    expect(() => CalendarDate.parse('2026-13-01'), throwsFormatException);
  });

  test('midnight has no time of day', () {
    final midnight = CalendarDate(2026, 12, 14).midnight;
    expect([midnight.hour, midnight.minute, midnight.second], [0, 0, 0]);
  });
}
