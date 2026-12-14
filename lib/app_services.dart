import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'data/app_settings.dart';
import 'data/collection_store.dart';
import 'domain/language_pack.dart';
import 'services/clip_player.dart';
import 'services/clip_recorder.dart';
import 'services/model_store.dart';
import 'services/transcriber.dart';

/// Everything the screens share, for the language pack in use.
class AppServices {
  AppServices({
    required this.packs,
    required this.pack,
    required this.store,
    required this.models,
    required this.scratch,
    required this.settingsFile,
    required AppSettings settings,
    ClipRecorder? recorder,
  }) : script = ValueNotifier(_validScript(pack, settings.script)),
       _settings = settings,
       _injectedRecorder = recorder;

  /// Loads every bundled pack and opens the collection for the chosen one.
  static Future<AppServices> load({String? packId}) async {
    final documents = await getApplicationDocumentsDirectory();
    final support = await getApplicationSupportDirectory();
    final temporary = await getTemporaryDirectory();
    final settingsFile = File('${support.path}/settings.json');
    final settings = await AppSettings.load(settingsFile);

    final packs = await _loadPacks();
    final chosen = packId ?? settings.packId;
    final pack = packs.firstWhere((pack) => pack.id == chosen, orElse: () => packs.first);

    return AppServices(
      packs: packs,
      pack: pack,
      store: await CollectionStore.open(Directory('${documents.path}/collections/${pack.id}')),
      models: ModelStore(Directory('${support.path}/models')),
      scratch: await Directory('${temporary.path}/clips').create(recursive: true),
      settingsFile: settingsFile,
      settings: settings.copyWith(packId: pack.id),
    );
  }

  final List<LanguagePack> packs;
  final LanguagePack pack;
  final CollectionStore store;
  final ModelStore models;

  /// Holds clips until they are saved or discarded.
  final Directory scratch;
  final File settingsFile;
  AppSettings _settings;

  /// The script text is shown and typed in.
  final ValueNotifier<String> script;

  // Created on first use, as each binds a platform plugin.
  late final recorder = _injectedRecorder ?? ClipRecorder();
  final ClipRecorder? _injectedRecorder;
  late final player = ClipPlayer();

  Future<void> chooseScript(String code) async {
    script.value = code;
    _settings = _settings.copyWith(script: code);
    await _settings.save(settingsFile);
  }

  /// Remembers [id] as the pack to open; the caller reloads the services.
  Future<void> rememberPack(String id) async {
    _settings = _settings.copyWith(packId: id);
    await _settings.save(settingsFile);
  }

  /// The first installed model, with the transcriber that runs it, or null.
  ({AsrModelInfo model, Transcriber transcriber})? get installedTranscriber {
    for (final model in pack.asrModels) {
      if (models.isInstalled(model)) {
        return (
          model: model,
          transcriber: SherpaOmnilingualTranscriber(
            modelPath: models.pathOf(model, model.files.firstWhere((file) => file.endsWith('.onnx'))),
            tokensPath: models.pathOf(model, 'tokens.txt'),
          ),
        );
      }
    }
    return null;
  }

  /// A fresh scratch path for a new clip.
  String scratchClipPath() => '${scratch.path}/${const Uuid().v4()}.wav';

  Future<void> dispose() async {
    await recorder.dispose();
    await player.dispose();
  }
}

String _validScript(LanguagePack pack, String? code) =>
    pack.scripts.any((script) => script.code == code) ? code! : pack.scripts.first.code;

Future<List<LanguagePack>> _loadPacks() async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  final paths = manifest.listAssets().where((path) => path.startsWith('assets/languages/') && path.endsWith('.json'));
  return [for (final path in paths) LanguagePack.parse(await rootBundle.loadString(path))];
}

/// Makes [AppServices] available to every screen below it.
class ServicesScope extends InheritedWidget {
  const ServicesScope({super.key, required this.services, required this.switchPack, required super.child});

  final AppServices services;

  /// Reopens the app's services for another language pack.
  final Future<void> Function(String packId) switchPack;

  static AppServices of(BuildContext context) => _scope(context).services;

  static Future<void> Function(String packId) switchPackOf(BuildContext context) => _scope(context).switchPack;

  static ServicesScope _scope(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ServicesScope>()!;

  @override
  bool updateShouldNotify(ServicesScope oldWidget) => services != oldWidget.services;
}
