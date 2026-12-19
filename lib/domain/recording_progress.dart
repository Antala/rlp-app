import 'recording.dart';

const _milestones = [10, 25, 50, 100, 250, 500];

/// The ids among [promptIds] that [speakerId] has recorded at least once.
Set<String> promptsRecordedBy(String speakerId, Iterable<Recording> recordings, Set<String> promptIds) => {
  for (final recording in recordings)
    if (recording.speaker == speakerId && promptIds.contains(recording.promptId)) recording.promptId!,
};

/// The counts that earn a badge when there are [total] prompts to record:
/// the fixed milestones below [total], then [total] itself.
List<int> milestonesFor(int total) => [..._milestones.where((milestone) => milestone < total), if (total > 0) total];

/// The milestone a speaker reaches by going from [before] to [after] of
/// [total] prompts recorded; null when none.
int? milestoneBetween({required int before, required int after, required int total}) =>
    milestonesFor(total).where((milestone) => before < milestone && after >= milestone).lastOrNull;

/// The first id in [shown] after [after], wrapping round to the start, that is
/// not in [recorded]; null when every one is.
String? nextUnrecorded(List<String> shown, {required String after, required Set<String> recorded}) {
  final start = shown.indexOf(after) + 1;
  return [...shown.skip(start), ...shown.take(start)].where((id) => !recorded.contains(id)).firstOrNull;
}
