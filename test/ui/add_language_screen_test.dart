import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/data/backend_link.dart';
import 'package:rlp_app/data/installed_packs.dart';
import 'package:rlp_app/domain/join_code.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/l10n/app_localizations.dart';
import 'package:rlp_app/services/pack_installer.dart';
import 'package:rlp_app/ui/add_language_screen.dart';

import '../support/fakes.dart';
import '../support/packs.dart';

void main() {
  late FakePackInstaller installer;
  late FakeBackendLink link;
  late List<String> linksOpened;
  late List<String> opened;
  Uri? joinedServer;

  const code = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  const joinText = '{"rlp":1,"url":"https://rlp.example/base","code":"$code"}';
  final packUrl = Uri.parse('https://packs.example/karenni/pack.json');

  setUp(() {
    installer = FakePackInstaller();
    link = FakeBackendLink();
    linksOpened = [];
    opened = [];
    joinedServer = null;
  });

  Future<void> showScreen(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: AddLanguageScreen(
        installer: installer,
        join: (packId, code) async {
          linksOpened.add(packId);
          await link.join(code);
        },
        open: (packId) async => opened.add(packId),
        joinedServer: (packId) async => joinedServer,
      ),
    ),
  );

  Future<void> paste(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
  }

  testWidgets('offers to scan or paste', (tester) async {
    await showScreen(tester);
    expect(find.text('Add a language'), findsOneWidget);
    expect(find.text('Scan code'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('a pasted pack link installs that pack and opens it', (tester) async {
    await showScreen(tester);
    await paste(tester, '$packUrl');

    expect(installer.requested, [packUrl]);
    expect(opened, ['karenni']);
    expect(link.joined, isEmpty);
  });

  testWidgets('a pasted join code installs the server\'s pack, then joins it once confirmed, then opens it', (
    tester,
  ) async {
    await showScreen(tester);
    await paste(tester, joinText);

    expect(installer.requested, [Uri.parse('https://rlp.example/base/v1/pack/pack.json')]);
    expect(find.text('Join rlp.example?'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Join')));
    await tester.pumpAndSettle();

    expect(linksOpened, ['karenni']);
    expect(link.joined, [JoinCode(server: Uri.parse('https://rlp.example/base'), code: code)]);
    expect(opened, ['karenni']);
  });

  testWidgets('a join code for a pack already installed from that server joins without installing again', (
    tester,
  ) async {
    final serverPack = Uri.parse('https://rlp.example/base/v1/pack/pack.json');
    installer.error = PackAlreadyInstalledException(
      InstalledPack(pack: karenniPack(), source: serverPack, directory: karenniDirectory),
    );
    await showScreen(tester);
    await paste(tester, joinText);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Join')));
    await tester.pumpAndSettle();

    expect(link.joined, hasLength(1));
    expect(opened, ['karenni']);
  });

  testWidgets(
    'a join code for a language already joined to a server is not joined again, says to leave it first, and opens',
    (tester) async {
      link.joinError = AlreadyJoinedException(Uri.parse('https://first.example'));
      await showScreen(tester);
      await paste(tester, joinText);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Join')));
      await tester.pumpAndSettle();

      expect(find.textContaining('already joined first.example'), findsOneWidget);
      expect(opened, ['karenni']);
    },
  );

  testWidgets('a join code for a server that publishes no language says so', (tester) async {
    installer.error = PackUnavailableException(404);
    await showScreen(tester);
    await paste(tester, joinText);

    expect(find.textContaining('publishes no language yet'), findsOneWidget);
    expect(opened, isEmpty);
  });

  testWidgets('a join that is cancelled joins nothing and opens nothing', (tester) async {
    await showScreen(tester);
    await paste(tester, joinText);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(link.joined, isEmpty);
    expect(opened, isEmpty);
  });

  testWidgets('a join the server refuses says so and opens nothing', (tester) async {
    link.joinError = JoinRefusedException();
    await showScreen(tester);
    await paste(tester, joinText);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Join')));
    await tester.pumpAndSettle();

    expect(find.textContaining('ask for a new one'), findsOneWidget);
    expect(opened, isEmpty);
  });

  testWidgets('a pack link for a language already installed from elsewhere says where from', (tester) async {
    installer.error = PackAlreadyInstalledException(karenniInstalled());
    await showScreen(tester);
    await paste(tester, 'https://other.example/pack.json');

    expect(find.text('Karenni is already installed, from packs.example.'), findsOneWidget);
    expect(opened, isEmpty);
  });

  final failures = <String, (Object, String)>{
    'a newer format': (PackFormatTooNewException(2), 'Update the app to use this language'),
    'a file not as listed': (PackFileRefusedException('fonts/x.ttf'), 'nothing was kept'),
    'a moved address': (PackMovedException(), 'has moved'),
    'no answer': (const SocketException('Connection refused'), 'Could not reach'),
    'no pack there': (PackUnavailableException(404), 'Could not reach'),
    'a silent server': (TimeoutException('No data'), 'Could not reach'),
    'an invalid pack': (LanguagePackException('Prompt x names missing library picture y.jpg'), 'y.jpg'),
  };
  for (final MapEntry(key: what, value: (error, message)) in failures.entries) {
    testWidgets('$what is explained and opens nothing', (tester) async {
      installer.error = error;
      await showScreen(tester);
      await paste(tester, '$packUrl');

      expect(find.textContaining(message), findsOneWidget);
      expect(opened, isEmpty);
    });
  }

  group('a pack installed from another address that no longer opens', () {
    final server = Uri.parse('https://rlp.example/base');
    final serverPack = Uri.parse('https://rlp.example/base/v1/pack/pack.json');

    Future<void> offerReplacement(WidgetTester tester, {String? text}) async {
      installer.error = PackInstalledElsewhereException(karenniPack());
      joinedServer = server;
      await showScreen(tester);
      await paste(tester, text ?? '$serverPack');
      expect(find.text('Replace Karenni?'), findsOneWidget);
      expect(find.textContaining('from rlp.example'), findsOneWidget);
    }

    testWidgets('is replaced from the server its language has joined, and opened, once confirmed', (tester) async {
      await offerReplacement(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Replace'));
      await tester.pumpAndSettle();

      expect(installer.replaced, [serverPack]);
      expect(opened, ['karenni']);
    });

    testWidgets('is replaced from the join code of the server it has joined, which is not joined again', (
      tester,
    ) async {
      link.status.value = LinkStatus.joined;
      link.server = server;
      await offerReplacement(tester, text: joinText);
      await tester.tap(find.widgetWithText(FilledButton, 'Replace'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Join'));
      await tester.pumpAndSettle();

      expect(find.textContaining('already joined rlp.example'), findsOneWidget);
      expect(installer.replaced, [serverPack]);
      expect(link.joined, isEmpty);
      expect(opened, ['karenni']);
    });

    testWidgets('is left as it was when cancelled', (tester) async {
      await offerReplacement(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();

      expect(installer.replaced, isEmpty);
      expect(opened, isEmpty);
    });

    testWidgets('says why a replacement failed, and opens nothing', (tester) async {
      installer.replaceError = PackFileRefusedException('fonts/x.ttf');
      await offerReplacement(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Replace'));
      await tester.pumpAndSettle();

      expect(find.textContaining('nothing was kept'), findsOneWidget);
      expect(opened, isEmpty);
    });

    testWidgets('is not replaced by another language the server now publishes', (tester) async {
      installer.replaceError = PackNotReplacedException(
        LanguagePack.parse(karenniJson().replaceFirst('"karenni"', '"other"').replaceFirst('"Karenni"', '"Other"')),
      );
      await offerReplacement(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Replace'));
      await tester.pumpAndSettle();

      expect(
        find.text('rlp.example now publishes Other, a different language, so nothing was replaced.'),
        findsOneWidget,
      );
      expect(opened, isEmpty);
    });

    testWidgets('is not replaced from any other server, naming the one it has joined', (tester) async {
      installer.error = PackInstalledElsewhereException(karenniPack());
      joinedServer = Uri.parse('https://other.example');
      await showScreen(tester);
      await paste(tester, '$serverPack');

      expect(find.text('Replace Karenni?'), findsNothing);
      expect(
        find.text(
          'Karenni on this phone no longer opens, and this address cannot replace it. '
          'Only other.example, the server it has joined, may.',
        ),
        findsOneWidget,
      );
      expect(installer.replaced, isEmpty);
      expect(opened, isEmpty);
    });

    testWidgets('is not replaced when its language has joined no server', (tester) async {
      installer.error = PackInstalledElsewhereException(karenniPack());
      await showScreen(tester);
      await paste(tester, '$serverPack');

      expect(find.text('Replace Karenni?'), findsNothing);
      expect(find.text('Karenni on this phone no longer opens, and this address cannot replace it.'), findsOneWidget);
      expect(installer.replaced, isEmpty);
      expect(opened, isEmpty);
    });
  });

  testWidgets('text that is neither a link nor a join code is refused before anything is fetched', (tester) async {
    await showScreen(tester);
    for (final text in ['karenni', 'http://packs.example/pack.json', '{"rlp":2}']) {
      await paste(tester, text);
      expect(find.text('That is not a language link or join code.'), findsOneWidget, reason: text);
    }
    expect(installer.requested, isEmpty);
  });
}
