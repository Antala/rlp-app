import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/domain/language_pack.dart';
import 'package:rlp_app/ui/common.dart';

PromptTopic topicWithIcon(String icon) => PromptTopic(id: 'topic', english: 'Topic', icon: icon, text: const {});

void main() {
  test('a topic shows the icon it names, or a speech bubble for a name the app does not know', () {
    expect(topicIcon(topicWithIcon('health')), Icons.local_hospital);
    expect(topicIcon(topicWithIcon('not-an-icon')), Icons.chat_bubble);
    expect(topicIcon(topicWithIcon('')), Icons.chat_bubble);
  });

  test('every Karenni topic has an icon of its own', () {
    final pack = LanguagePack.parse(File('assets/languages/karenni.json').readAsStringSync());
    final generic = pack.topics.where((topic) => topic.id != 'everyday' && topicIcon(topic) == Icons.chat_bubble);
    expect(generic.map((topic) => topic.id), isEmpty);
  });
}
