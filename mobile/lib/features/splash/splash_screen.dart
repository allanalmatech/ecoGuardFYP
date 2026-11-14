import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/river_art.dart';
import '../../providers.dart';

/// Opening screen: the river draws itself across a survey map, then the mark
/// and name settle in. Under 2 seconds, and instant when motion is reduced.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.isCompleted) return;
    if (reducedMotion(context)) {
      _c.value = 1;
      Future.delayed(const Duration(milliseconds: 500), _leave);
    } else {
      _c.forward().whenComplete(() => Future.delayed(const Duration(milliseconds: 250), _leave));
    }
  }

  void _leave() {
    if (!mounted) return;
    final chosen = ref.read(settingsProvider).languageChosen;
    context.go(chosen ? '/home' : '/welcome');
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final draw = CurvedAnimation(parent: _c, curve: const Interval(0, 0.75, curve: Curves.easeInOutCubic));
    final settle = CurvedAnimation(parent: _c, curve: const Interval(0.45, 1, curve: Eco.curve));
    return Scaffold(
      backgroundColor: Eco.ink,
      body: Semantics(
        label: 'EcoGuard',
        child: Stack(fit: StackFit.expand, children: [
          AnimatedBuilder(animation: draw, builder: (_, __) => CustomPaint(painter: RiverPainter(progress: draw.value))),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: FadeTransition(
                opacity: settle,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(settle),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const EcoMark(size: 76),
                    const SizedBox(height: 20),
                    Text('EcoGuard', style: EcoText.hero.copyWith(color: Colors.white, fontSize: 44)),
                    const SizedBox(height: 6),
                    Text(context.t('splash_tagline'), style: EcoText.body.copyWith(color: const Color(0xFFB9CDBF))),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
