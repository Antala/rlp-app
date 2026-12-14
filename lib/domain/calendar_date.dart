/// A day with no time of day, so that nothing stored or exported carries a
/// timestamp precise enough to help identify a speaker.
class CalendarDate {
  CalendarDate(this.year, this.month, this.day) {
    if (month < 1 || month > 12 || day < 1 || day > 31) {
      throw FormatException('Not a calendar date: $year-$month-$day');
    }
  }

  factory CalendarDate.fromDateTime(DateTime time) => CalendarDate(time.year, time.month, time.day);

  factory CalendarDate.today() => CalendarDate.fromDateTime(DateTime.now());

  /// Parses `YYYY-MM-DD` and nothing else.
  factory CalendarDate.parse(String text) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
    if (match == null) {
      throw FormatException('Expected YYYY-MM-DD', text);
    }
    return CalendarDate(int.parse(match[1]!), int.parse(match[2]!), int.parse(match[3]!));
  }

  final int year;
  final int month;
  final int day;

  DateTime get midnight => DateTime(year, month, day);

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is CalendarDate && other.year == year && other.month == month && other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);
}
