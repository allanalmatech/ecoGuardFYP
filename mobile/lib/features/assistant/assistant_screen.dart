import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/strings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/tactile.dart';
import '../../providers.dart';
import 'assistant_engine.dart';

class _Line {
  const _Line.user(this.text) : reply = null;
  _Line.guide(GuideReply this.reply) : text = reply.text;

  final String text;
  final GuideReply? reply;
}

/// Chat with the guide. Questions can be typed, or picked from suggestions
/// so nobody has to type at all.
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _lines = <_Line>[];
  late final AssistantEngine _engine = AssistantEngine(ref.read(servicesProvider).strings);

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _ask(String question) {
    final text = question.trim();
    if (text.isEmpty) return;
    setState(() {
      _lines
        ..add(_Line.user(text))
        ..add(_Line.guide(_engine.answer(text)));
      _input.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: Eco.smooth, curve: Eco.curve);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('bot_title')),
        leading: IconButton(tooltip: t('back'), icon: const Icon(Icons.arrow_back_rounded), onPressed: () => context.pop()),
      ),
      body: Column(children: [
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              _Bubble(text: t('bot_hello'), mine: false),
              if (_lines.isEmpty) _Suggestions(_engine.starters, onPick: (topic) => _ask(t(topic.questionKey))),
              for (final line in _lines) ...[
                _Bubble(text: line.text, mine: line.reply == null),
                if (line.reply?.topic?.route != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TactileButton(
                        label: t(line.reply!.topic!.routeLabelKey!),
                        icon: Icons.arrow_forward_rounded,
                        expand: false,
                        onPressed: () => context.push(line.reply!.topic!.route!),
                      ),
                    ),
                  ),
                if (line == _lines.last && line.reply != null && line.reply!.suggestions.isNotEmpty)
                  _Suggestions(line.reply!.suggestions, onPick: (topic) => _ask(t(topic.questionKey))),
              ],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  textInputAction: TextInputAction.send,
                  onSubmitted: _ask,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(hintText: t('bot_input')),
                ),
              ),
              const SizedBox(width: 10),
              Semantics(
                button: true,
                label: t('bot_send'),
                excludeSemantics: true,
                child: Material(
                  color: Eco.green,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _ask(_input.text),
                    child: const SizedBox(width: Eco.touch, height: Eco.touch, child: Icon(Icons.send_rounded, color: Colors.white)),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, required this.mine});

  final String text;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.82),
        decoration: BoxDecoration(
          color: mine ? Eco.green : Eco.paper,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 4),
            bottomRight: Radius.circular(mine ? 4 : 18),
          ),
          border: mine ? null : Border.all(color: Eco.line),
          boxShadow: [BoxShadow(color: mine ? Eco.greenEdge : Eco.line, offset: const Offset(0, 3))],
        ),
        child: Text(text, style: EcoText.body.copyWith(color: mine ? Colors.white : Eco.ink)),
      ),
    );
  }
}

class _Suggestions extends StatelessWidget {
  const _Suggestions(this.topics, {required this.onPick});

  final List<GuideTopic> topics;
  final ValueChanged<GuideTopic> onPick;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        for (final topic in topics)
          ActionChip(
            label: Text(context.t(topic.questionKey), style: EcoText.soft.copyWith(color: Eco.ink, fontWeight: FontWeight.w700)),
            backgroundColor: Eco.raised,
            side: const BorderSide(color: Eco.lineStrong),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            onPressed: () => onPick(topic),
          ),
      ]),
    );
  }
}
