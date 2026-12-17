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
  BackgroundUploads._(this._uploaders);

  /// Starts uploading each of [packIds] that is joined, from its collection under [collections].
  static Future<BackgroundUploads> open(
    Iterable<String> packIds, {
    required Directory collections,
    required SecretStore secrets,
    required ScratchSpace scratch,
    Connect connect = SyncClient.new,
  }) async {
    final uploaders = <Uploader>[];
    for (final packId in packIds) {
      try {
        final link = await BackendLink.open(secrets, packId: packId);
        if (link.status.value != LinkStatus.joined) continue;

        final store = await CollectionStore.open(Directory('${collections.path}/$packId'));
        final ledger = await SyncLedger.open(File('${store.root.path}/sync.json'));
        final pictures = await SpeakerPictureStore.open(
          File('${store.root.path}/pictures.json'),
          speakers: {
            for (final speaker in store.speakers)
              if (!speaker.withdrawn) speaker.id,
          },
        );
        Future<void> withdraw(String speakerId) =>
            withdrawOnPhone(speakerId, store: store, scratch: scratch, pictures: pictures, ledger: ledger);
        uploaders.add(
          Uploader(store: store, ledger: ledger, link: link, withdraw: withdraw, connect: connect)..start(),
        );
      } on Exception {
        // Leave out a pack that cannot be read, so that the others still upload.
        // TODO: tell the user a joined pack cannot be read, as its withdrawals wait until it can.
        continue;
      }
    }
    return BackgroundUploads._(uploaders);
  }

  final List<Uploader> _uploaders;

  /// Uploads in the background, as [Uploader.uploadSoon] does.
  void uploadSoon() {
    for (final uploader in _uploaders) {
      uploader.uploadSoon();
    }
  }

  /// Stops uploading, and completes once nothing more is written to any collection.
  Future<void> close() => Future.wait([for (final uploader in _uploaders) uploader.close()]);
}
