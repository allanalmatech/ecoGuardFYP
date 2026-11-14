import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// The EcoGuard motif: a river drawn as on a survey map, with the protected
/// band either side of it. [progress] 0..1 draws the river from source to
/// mouth; it is the app's signature animation (splash and report sent).
class RiverPainter extends CustomPainter {
  RiverPainter({required this.progress, this.showBuffer = true, this.contours = true});

  final double progress;
  final bool showBuffer;
  final bool contours;

  Path _river(Size s) {
    final w = s.width, h = s.height;
    return Path()
      ..moveTo(-0.05 * w, 0.78 * h)
      ..cubicTo(0.18 * w, 0.62 * h, 0.28 * w, 0.90 * h, 0.46 * w, 0.68 * h)
      ..cubicTo(0.62 * w, 0.48 * h, 0.72 * w, 0.66 * h, 0.84 * w, 0.52 * h)
      ..cubicTo(0.92 * w, 0.43 * h, 0.98 * w, 0.40 * h, 1.05 * w, 0.34 * h);
  }

  Path _trim(Path source, double t) {
    final out = Path();
    for (final PathMetric metric in source.computeMetrics()) {
      out.addPath(metric.extractPath(0, metric.length * t.clamp(0.0, 1.0)), Offset.zero);
    }
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (contours) {
      final line = Paint()
        ..color = Eco.contour
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      for (var i = 0; i < 7; i++) {
        final y = size.height * (0.08 + i * 0.14);
        final path = Path()..moveTo(-10, y);
        for (var x = 0.0; x <= size.width + 40; x += 40) {
          path.quadraticBezierTo(x + 20, y + math.sin((x / 90) + i) * 14, x + 40, y + math.cos((x / 70) + i * 2) * 6);
        }
        canvas.drawPath(path, line);
      }
    }
    final drawn = _trim(_river(size), progress);
    final width = size.shortestSide;
    if (showBuffer) {
      canvas.drawPath(
          drawn,
          Paint()
            ..color = Eco.laterite.withValues(alpha: 0.30)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = width * 0.20);
    }
    canvas.drawPath(
        drawn,
        Paint()
          ..color = Eco.water
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = width * 0.035);
    canvas.drawPath(
        drawn,
        Paint()
          ..color = Eco.shoot
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = math.max(1.5, width * 0.006));
  }

  @override
  bool shouldRepaint(RiverPainter old) => old.progress != progress;
}

/// The app mark: a reed shoot over a ripple, on a deep green tile.
class EcoMark extends StatelessWidget {
  const EcoMark({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Eco.ink,
        borderRadius: BorderRadius.circular(size * 0.26),
        border: Border.all(color: Eco.contour, width: 2),
        boxShadow: const [BoxShadow(color: Colors.black, offset: Offset(0, 4))],
      ),
      child: CustomPaint(painter: _MarkPainter()),
    );
  }
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final u = s.width / 64;
    Paint stroke(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w * u;
    final ripple = Path()
      ..moveTo(10 * u, 40 * u)
      ..cubicTo(18 * u, 30 * u, 24 * u, 46 * u, 32 * u, 36 * u)
      ..cubicTo(40 * u, 26 * u, 46 * u, 42 * u, 54 * u, 36 * u);
    canvas.drawPath(ripple, stroke(Eco.shoot, 5));
    final reed = Path()
      ..moveTo(32 * u, 30 * u)
      ..lineTo(32 * u, 14 * u)
      ..moveTo(32 * u, 22 * u)
      ..cubicTo(26 * u, 21 * u, 23 * u, 17 * u, 23 * u, 13 * u)
      ..moveTo(32 * u, 26 * u)
      ..cubicTo(38 * u, 25 * u, 41 * u, 21 * u, 41 * u, 17 * u);
    canvas.drawPath(reed, stroke(Eco.paper, 4));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Rings spreading from a centre, like a stone dropped in water. Drawn behind
/// the report button to pull the eye to it.
class RipplePainter extends CustomPainter {
  RipplePainter(this.t, {this.color = Eco.shoot});

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final maxR = size.shortestSide / 2;
    for (var i = 0; i < 3; i++) {
      final phase = (t + i / 3) % 1.0;
      canvas.drawCircle(
          centre,
          maxR * (0.55 + 0.45 * phase),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = color.withValues(alpha: (1 - phase) * 0.55));
    }
  }

  @override
  bool shouldRepaint(RipplePainter old) => old.t != t;
}
