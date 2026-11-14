import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/river_art.dart';
import '../../core/widgets/tactile.dart';
import '../../domain/models.dart';
import '../../providers.dart';
import '../auth/auth_sheet.dart';

/// Confirmation. Says truthfully where the report is: with the officers, or
/// safe on the phone waiting for a connection. Signing up is offered here,
/// after the job is done, so it can never get in the way of reporting.
class SentScreen extends ConsumerStatefulWidget {
  const SentScreen({super.key, required this.reportId});

  final String reportId;

  @override
  ConsumerState<SentScreen> createState() => _SentScreenState();
}

class _SentScreenState extends ConsumerState<SentScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status == AnimationStatus.dismissed) {
      if (reducedMotion(context)) {
        _c.value = 1;
      } else {
        _c.forward();
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final report = ref.watch(reportsProvider).byId(widget.reportId);
    final signedIn = ref.watch(sessionProvider).signedIn;
    if (report == null) return Scaffold(body: EmptyState(icon: Icons.search_off_rounded, title: t('report_missing')));
    final sent = report.syncState == SyncState.sent;
    final failed = report.syncState == SyncState.failed;
    final code = report.trackingCode;

    return Scaffold(
      backgroundColor: Eco.ink,
      body: Stack(fit: StackFit.expand, children: [
        AnimatedBuilder(animation: _c, builder: (_, __) => CustomPaint(painter: RiverPainter(progress: Curves.easeInOutCubic.transform(_c.value)))),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ScaleTransition(
                scale: CurvedAnimation(parent: _c, curve: const Interval(0.3, 0.8, curve: Curves.easeOutBack)),
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: sent ? Eco.shoot : (failed ? Eco.laterite : Eco.sun),
                    shape: BoxShape.circle,
                    boxShadow: const [BoxShadow(color: Colors.black, offset: Offset(0, 5))],
                  ),
                  child: Icon(sent ? Icons.check_rounded : (failed ? Icons.priority_high_rounded : Icons.schedule_send_rounded), size: 52, color: Eco.ink),
                ),
              ),
              const SizedBox(height: 22),
              Semantics(
                liveRegion: true,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t(sent ? 'sent_title' : (failed ? 'sent_failed_title' : 'sent_saved_title')), style: EcoText.hero.copyWith(color: Colors.white)),
                  const SizedBox(height: 10),
                  Text(failed ? failureText(context, report.lastError ?? 'error_generic') : t(sent ? 'sent_body' : 'sent_saved_body'),
                      style: EcoText.body.copyWith(color: const Color(0xFFD5E2D8))),
                ]),
              ),
              const SizedBox(height: 20),
              if (code != null)
                Tile(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: code));
                    showNote(context, t('sent_code_copied'));
                  },
                  semanticLabel: '${t('sent_code')} $code',
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t('sent_code'), style: EcoText.soft),
                        Text(code, style: EcoText.title.copyWith(letterSpacing: 1)),
                      ]),
                    ),
                    const Icon(Icons.copy_rounded, color: Eco.inkSoft),
                  ]),
                ),
              if (report.inBuffer == true) ...[
                const SizedBox(height: 12),
                Tag(t('sent_in_buffer'), icon: Icons.priority_high_rounded, color: Eco.lateriteSoft, textColor: Eco.lateriteEdge),
              ],
              const Spacer(),
              if (!signedIn) ...[
                Text(t('sent_join'), style: EcoText.body.copyWith(color: Colors.white)),
                const SizedBox(height: 12),
                TactileButton(
                  label: t('sent_join_action'),
                  icon: Icons.workspace_premium_rounded,
                  style: TactileStyle.sun,
                  onPressed: () => showAuthSheet(context, startWithRegister: true),
                ),
                const SizedBox(height: 8),
              ],
              if (failed)
                TactileButton(label: t('sent_retry'), icon: Icons.refresh_rounded, onPressed: () => ref.read(reportsProvider).retry(report))
              else
                TactileButton(label: t('sent_done'), style: TactileStyle.plain, onPressed: () => context.go('/home')),
            ]),
          ),
        ),
      ]),
    );
  }
}
