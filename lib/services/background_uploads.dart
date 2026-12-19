import 'dart:io';

import '../data/backend_link.dart';
import '../data/collection_store.dart';
import '../data/speaker_picture_store.dart';
import '../data/sync_ledger.dart';
import 'scratch_space.dart';
import 'sync_client.dart';
import 'uploader.dart';
import 'withdrawal.dart';

/// Uploads the collections of joined language packs that are not open, so
/// that their recordings and withdrawals reach their servers whichever pack
/// is in use.
///
/// The open pack's collection must not be among them, as only one copy of a
/// collection may write to it.
class BackgroundUploads {
  BackgroundUploads._(this._uploaders, this.unreadable);

  /// Starts uploading each of [packIds] that is joined, from its collection under [collections], leaving out
  /// each that cannot be read.
  static Future<BackgroundUploads> open(
    Iterable<String> packIds, {
    required Directory collections,
    required SecretStore secrets,
    required ScratchSpace scratch,
    Connect connect = SyncClient.new,
  }) async {
    final uploaders = <Uploader>[];
    final unreadable = <String>[];
    for (final packId in packIds) {
      final BackendLink link;
      try {
        link = await BackendLink.open(secrets, packId: packId);
      } on Exception {
        // Treat a pack whose join cannot be read as not joined, rather than as unreadable recordings.
        continue;
      }
      if (link.status.value != LinkStatus.joined) continue;

      final collection = Directory('${collections.path}/$packId');
      final SyncLedger ledger;
      final CollectionStore store;
      final SpeakerPictureStore pictures;
      try {
        // Read the ledger first, as opening the store tidies its files.
        ledger = await SyncLedger.open(File('${collection.path}/sync.json'));
        store = await CollectionStore.open(collection);
        pictures = await SpeakerPictureStore.open(
          File('${store.root.path}/pictures.json'),
          speakers: {
            for (final speaker in store.speakers)
              if (!speaker.withdrawn) speaker.id,
          },
        );
      } on Exception {
        unreadable.add(packId);
        continue;
      }
      // TODO(follow-up to Antala/rlp-app#98, issue to raise): forget the speaker in settings.json at once, once
      // one writer owns that file; until then the open language's AppServices would overwrite the change, so it
      // waits for this pack to open.
      Future<void> withdraw(String speakerId) =>
          withdrawOnPhone(speakerId, store: store, scratch: scratch, pictures: pictures, ledger: ledger);
      uploaders.add(Uploader(store: store, ledger: ledger, link: link, withdraw: withdraw, connect: connect)..start());
    }
    return BackgroundUploads._(uploaders, unreadable);
  }

  final List<Uploader> _uploaders;

  /// The joined packs left out because their recordings cannot be read, so nothing of theirs uploads.
  final List<String> unreadable;

  /// Uploads in the background, as [Uploader.uploadSoon] does.
  void uploadSoon() {
    for (final uploader in _uploaders) {
      uploader.uploadSoon();
    }
  }

  /// Stops uploading, and completes once nothing more is written to any collection.
  Future<void> close() => Future.wait([for (final uploader in _uploaders) uploader.close()]);
}
