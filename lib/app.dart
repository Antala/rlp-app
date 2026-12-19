import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_services.dart';
import 'data/backend_link.dart';
import 'data/installed_packs.dart';
import 'data/serial_queue.dart';
import 'domain/break_watch.dart';
import 'l10n/app_localizations.dart';
import 'services/background_uploads.dart';
import 'services/network_cost.dart';
import 'services/pack_installer.dart';
import 'ui/add_language_screen.dart';
import 'ui/common.dart';
import 'ui/home_screen.dart';
import 'ui/unreadable_pack_screen.dart';

class RlpApp extends StatefulWidget {
  const RlpApp({
    super.key,
    required this.services,
    this.secrets = const KeychainSecretStore(),
    this.load = AppServices.load,
    this.updated = const [],
    this.metered = isNetworkMetered,
    this.now = DateTime.now,
  });

  /// Whether the phone's network is metered, so that updates wait for another unless allowed.
  final Future<bool> Function() metered;

  final AppServices services;

  /// The packs updated as the app started, to tell the volunteer.
  final List<PackUpdate> updated;

  /// Where every pack's server join is kept.
  final SecretStore secrets;

  /// Opens the services for another pack, as [AppServices.load] does.
  final Future<AppServices> Function({String? packId}) load;

  /// The current time, to tell how long the app was out of sight.
  final DateTime Function() now;

  @override
  State<RlpApp> createState() => _RlpAppState();
}

class _RlpAppState extends State<RlpApp> {
  late AppServices _services = widget.services;
  late final AppLifecycleListener _lifecycle;
  late final _break = BreakWatch(now: widget.now);
  late Future<BackgroundUploads> _others;
  final _switches = SerialQueue();
  final _unreadable = ValueNotifier<List<String>>(const []);

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: _break.left,
      // Forget who was recording after a break, as the phone may have passed to someone else.
      onShow: () {
        if (_break.cameBack()) _services.forgetRecorder();
      },
      onResume: () {
        _services.uploader.uploadSoon();
        unawaited(_others.then((others) => others.uploadSoon()));
      },
    );
    _services.uploader.start();
    _others = _uploadOthers(_services);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_checkForUpdates()));
  }

  /// Downloads any update to an installed pack, to take its place at the next start, unless the network is metered
  /// and the volunteer has not allowed mobile data.
  Future<void> _checkForUpdates() async {
    if (!_services.updateOnMobileData && await widget.metered()) return;
    try {
      await _services.installer.updateInstalled();
    } on Exception {
      // The next start checks again.
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_others.then((others) => others.close()));
    _unreadable.dispose();
    super.dispose();
  }

  /// Uploads every joined pack but the one [services] has open.
  Future<BackgroundUploads> _uploadOthers(AppServices services) async {
    final others = await BackgroundUploads.open(
      [
        for (final pack in services.packs)
          if (pack.id != services.pack.id) pack.id,
      ],
      collections: services.store.root.parent,
      secrets: widget.secrets,
      scratch: services.scratch,
      connect: services.connect,
    );
    if (mounted) _unreadable.value = others.unreadable;
    return others;
  }

  /// Opens [packId] once any switch under way has finished, so that no collection is ever open twice.
  Future<void> _switchPack(String packId) => _switches.run(() async {
    if (packId == _services.pack.id) return;
    // The pack about to open is among the others.
    await (await _others).close();
    AppServices? next;
    try {
      next = await widget.load(packId: packId);
      await next.rememberPack(packId);
    } catch (_) {
      try {
        await next?.dispose();
      } finally {
        if (mounted) _others = _uploadOthers(_services);
      }
      rethrow;
    }
    if (!mounted) {
      await next.dispose();
      return;
    }
    final previous = _services;
    setState(() => _services = next!);
    next.uploader.start();
    try {
      await previous.dispose();
    } on Exception {
      // The new pack is open, so leftovers of the old one do not fail the switch.
    } finally {
      if (mounted) _others = _uploadOthers(next);
    }
  });

  @override
  Widget build(BuildContext context) {
    return ServicesScope(
      services: _services,
      secrets: widget.secrets,
      switchPack: _switchPack,
      unreadablePacks: _unreadable,
      child: _materialApp(_UpdateNotice(updated: widget.updated, child: const HomeScreen())),
    );
  }
}

/// Shows [child], telling the volunteer once of each pack in [updated].
class _UpdateNotice extends StatefulWidget {
  const _UpdateNotice({required this.updated, required this.child});

  final List<PackUpdate> updated;
  final Widget child;

  @override
  State<_UpdateNotice> createState() => _UpdateNoticeState();
}

class _UpdateNoticeState extends State<_UpdateNotice> {
  @override
  void initState() {
    super.initState();
    if (widget.updated.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final update in widget.updated) {
        context.showMessage(context.strings.packUpdated(update.name, update.version));
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Shown at start-up when no language is installed: adds one, then runs [RlpApp] with it open.
class AddLanguageApp extends StatefulWidget {
  const AddLanguageApp({
    super.key,
    required this.installer,
    this.secrets = const KeychainSecretStore(),
    this.load = AppServices.load,
  });

  final PackInstaller installer;

  /// Where every pack's server join is kept.
  final SecretStore secrets;

  /// Opens the services for a pack, as [AppServices.load] does.
  final Future<AppServices> Function({String? packId}) load;

  @override
  State<AddLanguageApp> createState() => _AddLanguageAppState();
}

class _AddLanguageAppState extends State<AddLanguageApp> {
  AppServices? _services;

  /// Opens [packId], and opens it again at the next start.
  Future<void> _open(String packId) async {
    final services = await widget.load(packId: packId);
    try {
      await services.rememberPack(packId);
    } catch (_) {
      await services.dispose();
      rethrow;
    }
    if (!mounted) {
      await services.dispose();
      return;
    }
    setState(() => _services = services);
  }

  @override
  Widget build(BuildContext context) {
    final services = _services;
    if (services != null) return RlpApp(services: services, secrets: widget.secrets, load: widget.load);
    return _materialApp(
      AddLanguageScreen(
        installer: widget.installer,
        join: (packId, code) async {
          final link = await BackendLink.open(widget.secrets, packId: packId);
          try {
            await link.join(code);
          } finally {
            link.dispose();
          }
        },
        open: _open,
        joinedServer: (packId) async {
          final link = await BackendLink.open(widget.secrets, packId: packId);
          try {
            return link.status.value == LinkStatus.joined ? link.server : null;
          } finally {
            link.dispose();
          }
        },
      ),
    );
  }
}

/// Shown at start-up in place of the app when the chosen pack's recordings cannot be read.
class UnreadablePackApp extends StatelessWidget {
  const UnreadablePackApp({super.key, required this.unreadable, required this.open});

  final UnreadablePackException unreadable;

  /// Opens another pack in place of the unreadable one.
  final Future<void> Function(String packId) open;

  @override
  Widget build(BuildContext context) => _materialApp(UnreadablePackScreen(unreadable: unreadable, open: open));
}

MaterialApp _materialApp(Widget home) => MaterialApp(
  onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
  debugShowCheckedModeBanner: false,
  theme: appTheme(Brightness.light),
  darkTheme: appTheme(Brightness.dark),
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  // Larger text for users with limited literacy, still growing with the phone's own setting.
  builder: (context, child) => MediaQuery.withClampedTextScaling(minScaleFactor: 1.15, child: child!),
  home: home,
);

ThemeData appTheme(Brightness brightness) {
  final base = ThemeData(colorSchemeSeed: const Color(0xFF00696E), brightness: brightness, useMaterial3: true);
  // Large touch targets for users with limited literacy.
  final colours = base.colorScheme;
  return base.copyWith(
    materialTapTargetSize: MaterialTapTargetSize.padded,
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: colours.surfaceContainerHigh,
      foregroundColor: colours.primary,
    ),
    chipTheme: base.chipTheme.copyWith(selectedColor: colours.surfaceContainerHighest),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(64, 56))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(64, 56))),
  );
}
