import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/break_watch.dart';

void main() {
  var now = DateTime(2026, 12, 19, 10);
  late BreakWatch watch;

  setUp(() {
    now = DateTime(2026, 12, 19, 10);
    watch = BreakWatch(now: () => now);
  });

  test('coming back after 30 minutes away is a break', () {
    watch.left();
    now = now.add(const Duration(minutes: 30));
    expect(watch.cameBack(), isTrue);
  });

  test('coming back sooner is not a break', () {
    watch.left();
    now = now.add(const Duration(minutes: 29));
    expect(watch.cameBack(), isFalse);
  });

  test('coming back without having left is not a break', () {
    now = now.add(const Duration(hours: 2));
    expect(watch.cameBack(), isFalse);
  });

  test('each absence is measured from when it began', () {
    watch.left();
    now = now.add(const Duration(minutes: 20));
    watch.left();
    now = now.add(const Duration(minutes: 20));
    expect(watch.cameBack(), isTrue);

    now = now.add(const Duration(hours: 1));
    watch.left();
    now = now.add(const Duration(minutes: 5));
    expect(watch.cameBack(), isFalse);
  });

  test('a clock set back is not a break', () {
    watch.left();
    now = now.subtract(const Duration(hours: 2));
    expect(watch.cameBack(), isFalse);
  });
}
