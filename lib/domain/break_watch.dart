/// Tells whether the app was out of sight long enough for the phone to have passed to someone else.
///
/// Holds the time it left in memory only, and forgets it on coming back.
class BreakWatch {
  BreakWatch({this._now = DateTime.now});

  /// How long out of sight counts as a break.
  static const length = Duration(minutes: 30);

  // The wall clock, as a monotonic stopwatch can stop while the phone sleeps.
  final DateTime Function() _now;
  DateTime? _left;

  /// Marks the app as out of sight, unless it already is.
  void left() => _left ??= _now();

  /// Whether the app was out of sight for at least [length]; false when it never left.
  bool cameBack() {
    final left = _left;
    _left = null;
    return left != null && _now().difference(left) >= length;
  }
}
