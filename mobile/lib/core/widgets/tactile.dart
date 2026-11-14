import 'package:flutter/material.dart';

import '../theme/tokens.dart';

enum TactileStyle { primary, plain, danger, sun, dark }

/// EcoGuard's button: a solid tile with a darker lower edge that sinks under
/// the finger. The physical feel tells first-time smartphone users "this can
/// be pressed" without relying on text.
class TactileButton extends StatefulWidget {
  const TactileButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.style = TactileStyle.primary,
    this.expand = true,
    this.busy = false,
    this.semanticHint,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final TactileStyle style;
  final bool expand;
  final bool busy;
  final String? semanticHint;

  @override
  State<TactileButton> createState() => _TactileButtonState();
}

class _TactileButtonState extends State<TactileButton> {
  bool _down = false;

  (Color face, Color edge, Color text) get _colors => switch (widget.style) {
        TactileStyle.primary => (Eco.green, Eco.greenEdge, Colors.white),
        TactileStyle.plain => (Eco.raised, Eco.lineStrong, Eco.ink),
        TactileStyle.danger => (Eco.laterite, Eco.lateriteEdge, Colors.white),
        TactileStyle.sun => (Eco.sun, Eco.sunEdge, Eco.ink),
        TactileStyle.dark => (Eco.ink, Colors.black, Colors.white),
      };

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.busy;
    final (face, edge, text) = _colors;
    final radius = BorderRadius.circular(Eco.r);
    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.busy)
          SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3, color: text))
        else if (widget.icon != null)
          Icon(widget.icon, color: text, size: 24),
        if (widget.busy || widget.icon != null) const SizedBox(width: 10),
        Flexible(child: Text(widget.label, textAlign: TextAlign.center, style: EcoText.label.copyWith(color: text))),
      ],
    );
    return Opacity(
      opacity: enabled || widget.busy ? 1 : 0.5,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: AnimatedContainer(
          duration: Eco.quick,
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, _down ? 3 : 0, 0),
          constraints: const BoxConstraints(minHeight: Eco.touch),
          decoration: BoxDecoration(
            color: face,
            borderRadius: radius,
            border: widget.style == TactileStyle.plain ? Border.all(color: Eco.lineStrong) : null,
            boxShadow: [BoxShadow(color: edge, offset: Offset(0, _down ? 1 : 4))],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: enabled ? widget.onPressed : null,
              onHighlightChanged: (v) => setState(() => _down = v),
              child: Semantics(
                hint: widget.semanticHint,
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14), child: content),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A raised paper tile. Tappable when [onTap] is given.
class Tile extends StatelessWidget {
  const Tile({super.key, required this.child, this.onTap, this.color = Eco.paper, this.edge = Eco.line, this.padding = const EdgeInsets.all(16), this.semanticLabel});

  final Widget child;
  final VoidCallback? onTap;
  final Color color;
  final Color edge;
  final EdgeInsets padding;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Eco.r);
    final body = Padding(padding: padding, child: child);
    return Semantics(
      label: semanticLabel,
      button: onTap != null,
      child: Container(
        decoration: BoxDecoration(
          color: color,
          borderRadius: radius,
          border: Border.all(color: edge),
          boxShadow: Eco.lift(edge),
        ),
        child: onTap == null
            ? body
            : Material(type: MaterialType.transparency, child: InkWell(borderRadius: radius, onTap: onTap, child: body)),
      ),
    );
  }
}

/// A small labelled marker. Always icon plus words, never colour alone.
class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.icon, this.color = Eco.shootSoft, this.textColor = Eco.ink});

  final String label;
  final IconData? icon;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 16, color: textColor), const SizedBox(width: 6)],
        Flexible(child: Text(label, style: EcoText.soft.copyWith(color: textColor, fontWeight: FontWeight.w700))),
      ]),
    );
  }
}

/// Slides and fades its child in once, after [delay]. Used for the single
/// entrance sequence on the home screen; skipped when motion is reduced.
class Entrance extends StatefulWidget {
  const Entrance({super.key, required this.child, this.delay = Duration.zero, this.enabled = true});

  final Widget child;
  final Duration delay;
  final bool enabled;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));

  @override
  void initState() {
    super.initState();
    if (!widget.enabled) {
      _c.value = 1;
    } else {
      Future.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(parent: _c, curve: Eco.curve);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(position: Tween(begin: const Offset(0, 0.08), end: Offset.zero).animate(curved), child: widget.child),
    );
  }
}
