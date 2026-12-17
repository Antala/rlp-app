import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/app.dart';
import 'package:rlp_app/app_services.dart';
import 'package:rlp_app/domain/language_pack.dart';

void main() {
  late List<LanguagePack> packs;
  late List<String> opened;

  setUp(() {
    final json = jsonDecode(File('assets/languages/karenni.json').readAsStringSync()) as Map<String, dynamic>;
    packs = [
      LanguagePack.parse(jsonEncode(json)),
      LanguagePack.parse(jsonEncode({...json, 'id': 'second', 'name': 'Second'})),
    ];
    opened = [];
  });

  UnreadablePackException unreadable(List<LanguagePack> packs) =>
      UnreadablePackException(pack: packs.first, packs: packs, cause: const FormatException('Not a collection row'));

  testWidgets('says the language cannot be opened, that nothing changed, and who can help', (tester) async {
    await tester.pumpWidget(UnreadablePackApp(unreadable: unreadable(packs), open: (id) async => opened.add(id)));

    expect(find.text('Karenni cannot be opened'), findsOneWidget);
    expect(find.textContaining('Nothing has been changed or deleted'), findsOneWidget);
    expect(find.textContaining('data holder'), findsOneWidget);
    expect(find.text('Open Karenni'), findsNothing);
  });

  testWidgets('opens another language in its place', (tester) async {
    await tester.pumpWidget(UnreadablePackApp(unreadable: unreadable(packs), open: (id) async => opened.add(id)));

    await tester.tap(find.text('Open Second'));
    await tester.pump();

    expect(opened, ['second']);
  });

  testWidgets('opens another language once however often it is tapped', (tester) async {
    final opening = Completer<void>();
    await tester.pumpWidget(
      UnreadablePackApp(
        unreadable: unreadable(packs),
        open: (id) {
          opened.add(id);
          return opening.future;
        },
      ),
    );

    await tester.tap(find.text('Open Second'));
    await tester.pump();
    await tester.tap(find.text('Open Second'));
    await tester.pump();
    opening.complete();
    await tester.pump();

    expect(opened, ['second']);
  });

  testWidgets('can be tried again after an open fails', (tester) async {
    await tester.pumpWidget(
      UnreadablePackApp(
        unreadable: unreadable(packs),
        open: (id) async {
          opened.add(id);
          throw const FileSystemException('unreadable');
        },
      ),
    );

    await tester.tap(find.text('Open Second'));
    await tester.pump();
    await tester.tap(find.text('Open Second'));
    await tester.pump();

    expect(opened, ['second', 'second']);
  });

  testWidgets('says so when the other language cannot be opened either', (tester) async {
    await tester.pumpWidget(
      UnreadablePackApp(
        unreadable: unreadable(packs),
        open: (id) async => throw const FileSystemException('unreadable'),
      ),
    );

    await tester.tap(find.text('Open Second'));
    await tester.pump();

    expect(find.textContaining('Could not open that language'), findsOneWidget);
  });

  testWidgets('with no other language, offers none', (tester) async {
    await tester.pumpWidget(
      UnreadablePackApp(unreadable: unreadable([packs.first]), open: (id) async => opened.add(id)),
    );

    expect(find.byType(OutlinedButton), findsNothing);
    expect(find.text('Karenni cannot be opened'), findsOneWidget);
  });
}
