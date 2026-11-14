import '../../core/i18n/strings.dart';

/// One thing the guide knows how to explain.
class GuideTopic {
  const GuideTopic(this.id, {this.route, this.routeLabelKey});

  final String id;

  /// Where the "take me there" button leads, when the answer has one.
  final String? route;
  final String? routeLabelKey;

  String get questionKey => 'bot_q_$id';
  String get answerKey => 'bot_a_$id';
  String get keywordsKey => 'bot_kw_$id';
}

class GuideReply {
  const GuideReply(this.text, {this.topic, this.suggestions = const []});

  final String text;
  final GuideTopic? topic;
  final List<GuideTopic> suggestions;
}

/// The in-app guide. It matches the question against keyword lists that live
/// in the language dictionaries, so it works offline, costs no data, answers
/// instantly on any phone, and learns a new language when a dictionary is
/// translated. It explains the app; it does not give legal advice.
class AssistantEngine {
  const AssistantEngine(this._strings);

  final Strings _strings;

  static const topics = <GuideTopic>[
    GuideTopic('report', route: '/report', routeLabelKey: 'bot_go_report'),
    GuideTopic('anonymous'),
    GuideTopic('offline'),
    GuideTopic('location'),
    GuideTopic('track'),
    GuideTopic('points'),
    GuideTopic('account'),
    GuideTopic('what'),
    GuideTopic('buffer'),
    GuideTopic('after'),
    GuideTopic('voice'),
    GuideTopic('language', route: '/settings', routeLabelKey: 'bot_go_settings'),
    GuideTopic('safety'),
  ];

  static const _starters = ['report', 'anonymous', 'offline', 'points'];

  List<GuideTopic> get starters => [for (final id in _starters) topics.firstWhere((t) => t.id == id)];

  static String normalise(String text) =>
      text.toLowerCase().replaceAll(RegExp(r"[^\p{L}\p{N}\s]", unicode: true), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Scores a topic: each keyword found in the question counts once, and
  /// multi-word keywords count double because they are more specific.
  int score(GuideTopic topic, String question) {
    final padded = ' ${normalise(question)} ';
    var total = 0;
    for (final raw in _strings.t(topic.keywordsKey).split(',')) {
      final keyword = normalise(raw);
      if (keyword.isEmpty) continue;
      // Whole-word start match, so "report" matches "reporting" but "art" does not match "start".
      if (padded.contains(' $keyword')) total += keyword.contains(' ') ? 2 : 1;
    }
    return total;
  }

  GuideReply answer(String question) {
    GuideTopic? best;
    var bestScore = 0;
    for (final topic in topics) {
      final s = score(topic, question);
      if (s > bestScore) {
        best = topic;
        bestScore = s;
      }
    }
    if (best == null) return GuideReply(_strings.t('bot_a_fallback'), suggestions: starters);
    final others = [for (final t in starters) if (t.id != best.id) t];
    return GuideReply(_strings.t(best.answerKey), topic: best, suggestions: others.take(2).toList());
  }
}
