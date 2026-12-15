import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_services.dart';
import 'l10n/app_localizations.dart';
import 'ui/home_screen.dart';

class RlpApp extends StatefulWidget {
  const RlpApp({super.key, required this.services});

  final AppServices services;

  @override
  State<RlpApp> createState() => _RlpAppState();
}

class _RlpAppState extends State<RlpApp> {
  late AppServices _services = widget.services;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => _services.uploader.uploadSoon());
    _services.uploader.start();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _switchPack(String packId) async {
    final next = await AppServices.load(packId: packId);
    await next.rememberPack(packId);
    if (!mounted) {
      await next.dispose();
      return;
    }
    final previous = _services;
    setState(() => _services = next);
    next.uploader.start();
    await previous.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ServicesScope(
      services: _services,
      switchPack: _switchPack,
      child: MaterialApp(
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
        home: const HomeScreen(),
      ),
    );
  }
}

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
