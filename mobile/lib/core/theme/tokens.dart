import 'package:flutter/material.dart';

/// EcoGuard's visual vocabulary. The same values drive the web portal
/// (web/src/styles.css), so both products read as one.
///
/// Identity: a survey map of a wetland. Deep papyrus green, river-mist
/// surfaces, laterite red (the colour of local murram soil) for urgency.
/// Depth comes from solid stacked edges, never from gradients.
abstract final class Eco {
  static const mist = Color(0xFFE9EEE6);
  static const paper = Color(0xFFF9FBF7);
  static const raised = Color(0xFFFFFFFF);
  static const ink = Color(0xFF0C2A20);
  static const inkSoft = Color(0xFF40574C);
  static const line = Color(0xFFCFD9CC);
  static const lineStrong = Color(0xFFA9B8A8);
  static const green = Color(0xFF17694A);
  static const greenEdge = Color(0xFF0E4732);
  static const shoot = Color(0xFF8FD14F);
  static const shootSoft = Color(0xFFE3F3CF);
  static const water = Color(0xFF1F6F86);
  static const waterSoft = Color(0xFFD9EBF0);
  static const laterite = Color(0xFFB5432A);
  static const lateriteEdge = Color(0xFF7E2D1B);
  static const lateriteSoft = Color(0xFFF6DFD8);
  static const sun = Color(0xFFE2A712);
  static const sunEdge = Color(0xFFA87A00);
  static const sunSoft = Color(0xFFFBEFC9);
  static const contour = Color(0xFF1D4636);

  static const display = 'Bricolage';
  static const body = 'Atkinson';

  static const r = 16.0;
  static const rLarge = 24.0;
  static const gap = 16.0;

  /// Smallest comfortable touch target (WCAG 2.5.5 asks for 44; we use 56).
  static const touch = 56.0;

  static const quick = Duration(milliseconds: 140);
  static const smooth = Duration(milliseconds: 320);
  static const curve = Cubic(0.2, 0.8, 0.2, 1);

  /// A hard lower edge plus a soft cast shadow: the "raised tile" look.
  static List<BoxShadow> lift([Color edge = line]) => [
        BoxShadow(color: edge, offset: const Offset(0, 3)),
        BoxShadow(color: ink.withValues(alpha: 0.10), offset: const Offset(0, 14), blurRadius: 22, spreadRadius: -10),
      ];
}

/// Text styles used directly where the theme's slots are not specific enough.
abstract final class EcoText {
  static const hero = TextStyle(fontFamily: Eco.display, fontSize: 34, height: 1.08, fontWeight: FontWeight.w700, letterSpacing: -0.8, color: Eco.ink);
  static const title = TextStyle(fontFamily: Eco.display, fontSize: 24, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: Eco.ink);
  static const heading = TextStyle(fontFamily: Eco.display, fontSize: 18, height: 1.2, fontWeight: FontWeight.w600, letterSpacing: -0.2, color: Eco.ink);
  static const body = TextStyle(fontFamily: Eco.body, fontSize: 16, height: 1.45, color: Eco.ink);
  static const soft = TextStyle(fontFamily: Eco.body, fontSize: 14, height: 1.4, color: Eco.inkSoft);
  static const label = TextStyle(fontFamily: Eco.body, fontSize: 16, height: 1.2, fontWeight: FontWeight.w700, color: Eco.ink);
  static const number = TextStyle(fontFamily: Eco.display, fontSize: 40, height: 1, fontWeight: FontWeight.w700, letterSpacing: -1, color: Eco.ink,
      fontFeatures: [FontFeature.tabularFigures()]);
}
