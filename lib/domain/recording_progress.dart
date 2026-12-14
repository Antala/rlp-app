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
