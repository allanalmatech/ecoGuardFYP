// Checks the offline guide against the real English dictionary.
import 'dart:io';

import 'package:eco_guard_app/core/i18n/strings.dart';
import 'package:eco_guard_app/features/assistant/assistant_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// A Strings that reads the dictionary from disk instead of the asset bundle.
class _FileStrings extends Strings {
  _FileStrings(this._map);
  final Map<String, String> _map;

  @override
  String t(String key, [Map<String, Object?> args = const {}]) => _map[key] ?? key;
}

void main() {
  final strings = _FileStrings(Strings.parse(File('assets/i18n/en.xml').readAsStringSync()));
  final engine = AssistantEngine(strings);

  test('every topic has a question, an answer and keywords', () {
    for (final topic in AssistantEngine.topics) {
      for (final key in [topic.questionKey, topic.answerKey, topic.keywordsKey]) {
        expect(strings.t(key), isNot(key), reason: 'missing $key');
      }
    }
  });

  test('its own suggested questions lead to the matching answers', () {
    for (final topic in AssistantEngine.topics) {
      expect(engine.answer(strings.t(topic.questionKey)).topic?.id, topic.id, reason: topic.id);
    }
  });

  test('understands everyday phrasing', () {
    expect(engine.answer('i have no data bundle').topic?.id, 'offline');
    expect(engine.answer('Will they know my name?').topic?.id, 'anonymous');
    expect(engine.answer('how can i get a voucher').topic?.id, 'points');
  });

  test('admits when it does not know', () {
    final reply = engine.answer('zzz qqq');
    expect(reply.topic, isNull);
    expect(reply.suggestions, isNotEmpty);
  });
}
