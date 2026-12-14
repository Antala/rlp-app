import 'recording.dart';

const _milestones = [10, 25, 50, 100, 250, 500];

/// The ids among [promptIds] that [speakerId] has recorded at least once.
Set<String> promptsRecordedBy(String speakerId, Iterable<Recording> recordings, Set<String> promptIds) => {
  for (final recording in recordings)
    if (recording.speaker == speakerId && promptIds.contains(recording.promptId)) recording.promptId!,
};

/// The milestone a speaker reaches by going from [before] to [after] of
/// [total] prompts recorded, [total] itself once all are; null when none.
int? milestoneBetween({required int before, required int after, required int total}) {
  if (before < total && after >= total) return total;
  final reached = _milestones.where((milestone) => milestone < total && before < milestone && after >= milestone);
  return reached.lastOrNull;
}
