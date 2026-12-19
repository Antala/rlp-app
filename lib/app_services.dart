import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'data/app_settings.dart';
import 'data/backend_link.dart';
import 'data/collection_store.dart';
import 'data/export.dart';
import 'data/installed_packs.dart';
import 'data/speaker_picture_store.dart';
import 'data/sync_ledger.dart';
import 'domain/calendar_date.dart';
import 'domain/consent_policy.dart';
import 'domain/language_pack.dart';
import 'domain/picture_library.dart';
import 'domain/speaker.dart';
import 'domain/speaker_picture.dart';
import 'services/clip_player.dart';
import 'services/clip_recorder.dart';
import 'services/file_sharer.dart';
import 'services/model_store.dart';
import 'services/pack_installer.dart';
import 'services/scratch_space.dart';
import 'services/sync_client.dart';
import 'services/transcriber.dart';
import 'services/uploader.dart';
import 'services/withdrawal.dart';

/// Thrown when [pack]'s recordings on this phone cannot be read. Its files are left as they were.
class UnreadablePackException implements Exception {
  const UnreadablePackException({required this.pack, required this.packs});

  final LanguagePack pack;

  /// Every installed pack, [pack] included.
  final List<LanguagePack> packs;

  @override
  String toString() => 'The recordings of ${pack.name} cannot be read';
}

/// Thrown when no language pack is installed, so there is nothing to open.
class NoPackInstalled implements Exception {
  @override
  String toString() => 'No language is installed';
}

/// Where language packs are installed.
Future<Directory> packsDirectory() async => Directory('${(await getApplicationSupportDirectory()).path}/packs');

/// The photos bundled with the app for packs to name.
Future<PictureLibrary> loadPictureLibrary() async =>
    PictureLibrary.parse(await rootBundle.loadString(PictureLibrary.creditsAsset));

/// Everything the screens share, for the language pack in use.
class AppServices {
  AppServices({
    required this.packs,
    required this.installed,
    required this.installer,
    required this.store,
    required this.ledger,
    required this.pictures,
    required this.models,
    required this.scratch,
    required this.settingsFile,
    required AppSettings settings,
    required this.link,
    this._recorder,
    this._player,
    this.sharer = const FileSharer(),
    this.connect = SyncClient.new,
  }) : script = ValueNotifier(_validScript(installed.pack, settings.script)),
       region = ValueNotifier(_validRegion(installed.pack, settings.region)),
       _settings = settings {
    uploader = Uploader(store: store, ledger: ledger, link: link, withdraw: withdraw, connect: connect);
  }

  /// Loads every installed pack and opens the collection for [packId], or else for the one last chosen.
  ///
  /// Fails with [NoPackInstalled] when there is none, and with an [ArgumentError] when [packId] is not installed.
  static Future<AppServices> load({String? packId}) async {
    final documents = await getApplicationDocumentsDirectory();
    final support = await getApplicationSupportDirectory();
    final temporary = await getTemporaryDirectory();
    final settingsFile = File('${support.path}/settings.json');
    final settings = await AppSettings.load(settingsFile);

    final library = await loadPictureLibrary();
    final installed = await loadInstalledPacks(Directory('${support.path}/packs'), library: library.names);
    if (installed.isEmpty) throw NoPackInstalled();
    final packs = [for (final each in installed) each.pack];
    final InstalledPack chosen;
    if (packId != null) {
      chosen = installed.firstWhere(
        (each) => each.pack.id == packId,
        orElse: () => throw ArgumentError.value(packId, 'packId', 'Not installed'),
      );
    } else {
      chosen = installed.firstWhere((each) => each.pack.id == settings.packId, orElse: () => installed.first);
    }
    final pack = chosen.pack;
    await PackFonts.app.load(chosen);

    final scratch = await ScratchSpace.open(temporary);
    final collection = Directory('${documents.path}/collections/${pack.id}');
    final SyncLedger ledger;
    final CollectionStore store;
    try {
      // Read the ledger first, as opening the store tidies its files.
      ledger = await SyncLedger.open(File('${collection.path}/sync.json'));
      store = await CollectionStore.open(collection);
    } on Exception {
      throw UnreadablePackException(pack: pack, packs: packs);
    }
    final services = AppServices(
      packs: packs,
      installed: chosen,
      installer: PackInstaller(
        Directory('${support.path}/packs'),
        library: library.names,
        allowLocalServer: kDebugMode,
      ),
      store: store,
      ledger: ledger,
      pictures: await SpeakerPictureStore.open(
        File('${store.root.path}/pictures.json'),
        speakers: _currentSpeakerIds(store).toSet(),
      ),
      models: ModelStore(Directory('${support.path}/models')),
      scratch: scratch,
      settingsFile: settingsFile,
      settings: settings.copyWith(packId: pack.id),
      link: await BackendLink.open(const KeychainSecretStore(), packId: pack.id),
    );
    try {
      await services.keepShownPictures();
    } on FileSystemException {
      // The next start-up keeps the pictures.
    }
    try {
      // Rewrite the settings so that the file names no speaker chosen to record.
      await settings.save(settingsFile);
      await services.forgetUnallowedSpeakers();
    } on FileSystemException {
      // Record and Check forget them when opened.
    }
    return services;
  }

  /// Opens [packId] in place of a pack that cannot be read, and opens it again at the next start.
  static Future<AppServices> loadInstead(String packId) async {
    final services = await load(packId: packId);
    try {
      await services.rememberPack(packId);
    } catch (_) {
      await services.dispose();
      rethrow;
    }
    return services;
  }

  /// Every installed pack, [pack] included.
  final List<LanguagePack> packs;

  /// The pack open, with its files.
  final InstalledPack installed;

  /// Installs more packs beside [installed].
  final PackInstaller installer;
  final CollectionStore store;

  /// What the server holds of [store].
  final SyncLedger ledger;

  /// The picture kept for each speaker to find their number by, chosen or shown.
  final SpeakerPictureStore pictures;
  final ModelStore models;

  final ScratchSpace scratch;

  /// The backend this phone uploads to, once joined.
  final BackendLink link;
  late final Uploader uploader;
  final FileSharer sharer;

  /// How to reach a server this phone has joined.
  final Connect connect;
  final File settingsFile;
  AppSettings _settings;
  final _recorderId = ValueNotifier<String?>(null);

  /// The script text is shown and typed in.
  final ValueNotifier<String> script;

  /// The country whose country-specific prompts are shown; null when the pack has none.
  final ValueNotifier<String?> region;

  // Created on first use, as each binds a platform plugin.
  ClipRecorder? _recorder;
  ClipPlayer? _player;

  LanguagePack get pack => installed.pack;

  /// The address the open pack was installed from.
  Uri get source => installed.source;

  /// One of the files the open pack lists.
  File fileOf(String path) => installed.fileOf(path);

  ClipRecorder get recorder => _recorder ??= ClipRecorder();

  ClipPlayer get player => _player ??= ClipPlayer();

  Future<void> chooseScript(String code) async {
    script.value = code;
    _settings = _settings.copyWith(script: code);
    await _settings.save(settingsFile);
  }

  Future<void> chooseRegion(String code) async {
    region.value = code;
    _settings = _settings.copyWith(region: code);
    await _settings.save(settingsFile);
  }

  /// Whether language updates may download on a metered network, such as mobile data.
  bool get updateOnMobileData => _settings.updateOnMobileData;

  Future<void> chooseUpdateOnMobileData(bool allowed) async {
    _settings = _settings.copyWith(updateOnMobileData: allowed);
    await _settings.save(settingsFile);
  }

  /// Remembers [id] as the pack to open at the next start.
  Future<void> rememberPack(String id) async {
    _settings = _settings.copyWith(packId: id);
    await _settings.save(settingsFile);
  }

  /// The speaker last chosen to record in the open pack since it opened, or null when none was, [forgetRecorder]
  /// has been called since, or [mayRecord] no longer allows them.
  Speaker? get rememberedRecorder => _allowed(_recorderId.value, mayRecord);

  /// Notifies when the speaker last chosen to record is chosen or forgotten.
  Listenable get recorderChanges => _recorderId;

  /// The speaker last chosen to check in the open pack, or null when none was or [mayCheck] no longer allows them.
  Speaker? get rememberedChecker => _allowed(_settings.checkers[pack.id], mayCheck);

  /// Remembers [speakerId] as the speaker last chosen to record in the open pack, until it closes.
  void rememberRecorder(String speakerId) => _recorderId.value = speakerId;

  /// Forgets the speaker last chosen to record, so that Record asks who is speaking.
  void forgetRecorder() => _recorderId.value = null;

  /// Remembers [speakerId] as the speaker last chosen to check in the open pack.
  Future<void> rememberChecker(String speakerId) async {
    _settings = _settings.copyWith(checkers: {..._settings.checkers, pack.id: speakerId});
    await _settings.save(settingsFile);
  }

  /// Forgets the open pack's remembered speaker and checker where [mayRecord] or [mayCheck] no longer allows them.
  Future<void> forgetUnallowedSpeakers() async {
    if (rememberedRecorder == null) forgetRecorder();
    final checkers = {..._settings.checkers};
    if (rememberedChecker == null) checkers.remove(pack.id);
    if (checkers.length == _settings.checkers.length) return;

    _settings = _settings.copyWith(checkers: checkers);
    await _settings.save(settingsFile);
  }

  Speaker? _allowed(String? speakerId, bool Function(Speaker?) allows) {
    if (speakerId == null) return null;
    final speaker = store.speaker(speakerId);
    return allows(speaker) ? speaker : null;
  }

  /// The first installed model, with the transcriber that runs it, or null.
  ({AsrModelInfo model, Transcriber transcriber})? get installedTranscriber {
    for (final model in pack.asrModels) {
      if (models.isInstalled(model)) {
        return (
          model: model,
          transcriber: SherpaOmnilingualTranscriber(
            modelPath: models.pathOf(model, model.files.firstWhere((file) => file.name.endsWith('.onnx')).name),
            tokensPath: models.pathOf(model, 'tokens.txt'),
          ),
        );
      }
    }
    return null;
  }

  /// Each current speaker's picture: the one kept for them, or else one derived from their id
  /// and moved on to the next free one where that is taken.
  Map<String, PictureChoice> get speakerPictures => assignChoices(_currentSpeakerIds(store), pictures.chosen);

  /// Keeps the picture shown to each current speaker who has not chosen one,
  /// so that it stays theirs whoever registers or withdraws later.
  Future<void> keepShownPictures() async {
    final chosen = pictures.chosen;
    final unkept = {
      for (final MapEntry(:key, :value) in speakerPictures.entries)
        if (!chosen.containsKey(key)) key: value,
    };
    if (unkept.isEmpty) return;
    await pictures.chooseAll(unkept);
  }

  /// Registers [speaker] as [CollectionStore.registerSpeaker] does, and keeps the picture shown to them.
  Future<void> registerSpeaker(Speaker speaker, {File? consentAudio}) async {
    await store.registerSpeaker(speaker, consentAudio: consentAudio);
    try {
      await keepShownPictures();
    } on FileSystemException {
      // The next start-up keeps the picture.
    }
  }

  /// Withdraws [speakerId] on the phone, as [withdrawOnPhone] does, and forgets them as the speaker or checker
  /// last chosen.
  Future<void> withdraw(String speakerId) async {
    await withdrawOnPhone(speakerId, store: store, scratch: scratch, pictures: pictures, ledger: ledger);
    await forgetUnallowedSpeakers();
  }

  /// Writes an export zip and hands it to the share sheet, deleting it once
  /// the sheet closes, whether or not it was shared.
  ///
  /// [origin] anchors the sheet on iPad.
  Future<void> shareExport({Rect? origin}) async {
    await scratch.deleteExports();
    final today = CalendarDate.today();
    final zip = scratch.exportFile(pack.id, today);
    try {
      await writeExport(store, zip, on: today);
      await sharer.share(zip, mimeType: 'application/zip', origin: origin);
    } finally {
      await scratch.delete(zip);
    }
  }

  /// Releases everything, each part even when another fails to release.
  Future<void> dispose() async {
    try {
      await uploader.close();
    } finally {
      try {
        await _recorder?.dispose();
      } finally {
        await _player?.dispose();
      }
    }
  }
}

/// The speakers who have not withdrawn, in registration order.
List<String> _currentSpeakerIds(CollectionStore store) => [
  for (final speaker in store.speakers)
    if (!speaker.withdrawn) speaker.id,
];

String _validScript(LanguagePack pack, String? code) =>
    pack.scripts.any((script) => script.code == code) ? code! : pack.scripts.first.code;

String? _validRegion(LanguagePack pack, String? code) =>
    pack.regions.any((region) => region.code == code) ? code : pack.regions.firstOrNull?.code;

/// Makes [AppServices] available to every screen below it.
class ServicesScope extends InheritedWidget {
  const ServicesScope({
    super.key,
    required this.services,
    required this.secrets,
    required this.switchPack,
    required this.unreadablePacks,
    required super.child,
  });

  final AppServices services;

  /// Where every pack's server join is kept.
  final SecretStore secrets;

  /// Reopens the app's services for another language pack.
  final Future<void> Function(String packId) switchPack;

  /// The joined packs other than the open one whose recordings cannot be read, so nothing of theirs uploads.
  final ValueListenable<List<String>> unreadablePacks;

  static AppServices of(BuildContext context) => _scope(context).services;

  static SecretStore secretsOf(BuildContext context) => _scope(context).secrets;

  static Future<void> Function(String packId) switchPackOf(BuildContext context) => _scope(context).switchPack;

  static ValueListenable<List<String>> unreadablePacksOf(BuildContext context) => _scope(context).unreadablePacks;

  static ServicesScope _scope(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ServicesScope>()!;

  @override
  bool updateShouldNotify(ServicesScope oldWidget) =>
      services != oldWidget.services || unreadablePacks != oldWidget.unreadablePacks;
}
