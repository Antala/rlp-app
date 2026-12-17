import '../data/collection_store.dart';
import '../data/speaker_picture_store.dart';
import '../data/sync_ledger.dart';
import 'scratch_space.dart';

/// Withdraws [speakerId] from [store] and deletes every export, as each holds
/// a copy of their recordings, then [ledger]'s record of them and their picture.
Future<void> withdrawOnPhone(
  String speakerId, {
  required CollectionStore store,
  required ScratchSpace scratch,
  required SpeakerPictureStore pictures,
  required SyncLedger ledger,
}) async {
  try {
    await store.withdraw(speakerId);
  } finally {
    await scratch.deleteExports();
  }
  await pictures.forget(speakerId);
  await ledger.prune(store);
}
