import 'package:flutter/material.dart';

import '../i18n/strings.dart';
import '../theme/tokens.dart';
import 'tactile.dart';

/// One stop on the first-run tour: the widget to point at and what to say.
class CoachStep {
  const CoachStep({required this.target, required this.titleKey, required this.bodyKey});

  final GlobalKey target;
  final String titleKey;
  final String bodyKey;
}

/// First-run tour. Dims the screen, cuts a hole around one control at a time
/// and explains it in a sentence. The person can leave at any step, and can
/// replay the tour from Settings.
class CoachMarks extends StatefulWidget {
  const CoachMarks({super.key, required this.steps, required this.onDone});

  final List<CoachStep> steps;
  final VoidCallback onDone;

  static OverlayEntry show(BuildContext context, List<CoachStep> steps, VoidCallback onDone) {
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => CoachMarks(
        steps: steps,
        onDone: () {
          entry.remove();
          onDone();
        },
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(entry);
    return entry;
  }

  @override
  State<CoachMarks> createState() => _CoachMarksState();
}

class _CoachMarksState extends State<CoachMarks> {
  int _index = 0;

  Rect? _targetRect() {
    final box = widget.steps[_index].target.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return (box.localToGlobal(Offset.zero) & box.size).inflate(8);
  }

  void _next() {
    if (_index >= widget.steps.length - 1) {
      widget.onDone();
    } else {
      setState(() => _index++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.steps[_index];
    final hole = _targetRect();
    final screen = MediaQuery.sizeOf(context);
    final last = _index == widget.steps.length - 1;
    // Put the explanation where the highlighted control is not.
    final cardOnTop = hole != null && hole.center.dy > screen.height / 2;
    return Material(
      type: MaterialType.transparency,
      child: Stack(children: [
        Positioned.fill(
          child: TweenAnimationBuilder<Rect?>(
            tween: RectTween(begin: hole, end: hole),
            duration: Eco.smooth,
            curve: Eco.curve,
            builder: (_, rect, __) => CustomPaint(painter: _ScrimPainter(rect)),
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          top: cardOnTop ? MediaQuery.paddingOf(context).top + 24 : null,
          bottom: cardOnTop ? null : MediaQuery.paddingOf(context).bottom + 24,
          child: Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Eco.paper,
                borderRadius: BorderRadius.circular(Eco.rLarge),
                boxShadow: const [BoxShadow(color: Colors.black, offset: Offset(0, 5))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(context.t(step.titleKey), style: EcoText.title),
                const SizedBox(height: 8),
                Text(context.t(step.bodyKey), style: EcoText.body),
                const SizedBox(height: 16),
                Row(children: [
                  // Progress dots: a real sequence, so position is shown.
                  for (var i = 0; i < widget.steps.length; i++)
                    AnimatedContainer(
                      duration: Eco.quick,
                      margin: const EdgeInsets.only(right: 6),
                      width: i == _index ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(color: i == _index ? Eco.green : Eco.line, borderRadius: BorderRadius.circular(4)),
                    ),
                  const Spacer(),
                  if (!last)
                    TextButton(
                      onPressed: widget.onDone,
                      style: TextButton.styleFrom(foregroundColor: Eco.inkSoft, minimumSize: const Size(64, 48)),
                      child: Text(context.t('tour_skip')),
                    ),
                  const SizedBox(width: 8),
                  TactileButton(label: context.t(last ? 'tour_done' : 'tour_next'), onPressed: _next, expand: false),
                ]),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _ScrimPainter extends CustomPainter {
  _ScrimPainter(this.hole);

  final Rect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final scrim = Paint()..color = Eco.ink.withValues(alpha: 0.82);
    final rect = hole;
    if (rect == null) {
      canvas.drawPath(full, scrim);
      return;
    }
    final cut = Path()..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(22)));
    canvas.drawPath(Path.combine(PathOperation.difference, full, cut), scrim);
    canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(22)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Eco.shoot);
  }

  @override
  bool shouldRepaint(_ScrimPainter old) => old.hole != hole;
}
