import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/calendar_date.dart';
import 'package:rlp_app/domain/recording.dart';
import 'package:rlp_app/domain/recording_progress.dart';

Recording recording(String id, String speakerId, {String? promptId}) => Recording(
  id: id,
  language: 'kyu',
  script: 'Kali',
  text: '',
  textStatus: TextStatus.none,
  english: 'Hello',
  mode: promptId == null ? RecordingMode.free : RecordingMode.phrase,
  promptId: promptId,
  speaker: speakerId,
  durationSeconds: 1,
  recordedOn: CalendarDate(2026, 12, 14),
  appVersion: '1.0.0',
);

void main() {
  group('promptsRecordedBy', () {
    test('counts each of the speaker\'s prompts once, and nobody else\'s', () {
      final recordings = [
        recording('r1', 'spk-000001', promptId: 'hello'),
        recording('r2', 'spk-000001', promptId: 'hello'),
        recording('r3', 'spk-000001', promptId: 'water'),
        recording('r4', 'spk-000002', promptId: 'bus'),
        recording('r5', 'spk-000001'),
      ];
      expect(promptsRecordedBy('spk-000001', recordings, {'hello', 'water', 'bus'}), {'hello', 'water'});
    });

    test('leaves out prompts not offered, such as another country\'s', () {
      final recordings = [recording('r1', 'spk-000001', promptId: 'call-000')];
      expect(promptsRecordedBy('spk-000001', recordings, {'hello'}), isEmpty);
    });
  });

  group('milestoneBetween', () {
    test('is null when no milestone is passed', () {
      expect(milestoneBetween(before: 3, after: 4, total: 653), isNull);
      expect(milestoneBetween(before: 10, after: 10, total: 653), isNull);
    });

    test('is the milestone reached', () {
      expect(milestoneBetween(before: 9, after: 10, total: 653), 10);
      expect(milestoneBetween(before: 24, after: 25, total: 653), 25);
      expect(milestoneBetween(before: 499, after: 500, total: 653), 500);
    });

    test('is every prompt once the last is recorded', () {
      expect(milestoneBetween(before: 652, after: 653, total: 653), 653);
      expect(milestoneBetween(before: 7, after: 8, total: 8), 8);
    });

    test('fires once when the total is itself a milestone', () {
      expect(milestoneBetween(before: 9, after: 10, total: 10), 10);
      expect(milestoneBetween(before: 10, after: 11, total: 10), isNull);
    });

    test('fires at a milestone below the total, then at the total', () {
      expect(milestoneBetween(before: 9, after: 10, total: 20), 10);
      expect(milestoneBetween(before: 19, after: 20, total: 20), 20);
    });

    test('is null when there is nothing to record', () {
      expect(milestoneBetween(before: 0, after: 0, total: 0), isNull);
    });
  });

  group('milestonesFor', () {
    test('is the milestones below the total, then the total', () {
      expect(milestonesFor(653), [10, 25, 50, 100, 250, 500, 653]);
      expect(milestonesFor(20), [10, 20]);
      expect(milestonesFor(10), [10]);
      expect(milestonesFor(8), [8]);
    });

    test('is empty when there is nothing to record', () {
      expect(milestonesFor(0), isEmpty);
    });
  });
  group('nextUnrecorded', () {
    const shown = ['a', 'b', 'c', 'd'];

    test('is the first one after the current that is not recorded', () {
      expect(nextUnrecorded(shown, after: 'a', recorded: {'a', 'b'}), 'c');
    });

    test('wraps round to the start of the list', () {
      expect(nextUnrecorded(shown, after: 'c', recorded: {'c', 'd'}), 'a');
    });

    test('is null when every one is recorded', () {
      expect(nextUnrecorded(shown, after: 'b', recorded: shown.toSet()), isNull);
    });

    test('starts at the top when the current one is not shown', () {
      expect(nextUnrecorded(shown, after: 'z', recorded: {'z', 'a'}), 'b');
    });
  });
}
