import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/river_art.dart';
import '../../core/widgets/tactile.dart';
import '../../domain/models.dart';
import '../../providers.dart';

/// Home. One job dominates the screen: take a photo of the problem.
/// Everything else is a single tap away and stays out of the way.
class HomeTab extends ConsumerWidget {
  const HomeTab({super.key, required this.reportKey, required this.helpKey, required this.onOpenTab});

  final GlobalKey reportKey;
  final GlobalKey helpKey;
  final ValueChanged<int> onOpenTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final reports = ref.watch(reportsProvider);
    final content = ref.watch(contentProvider);
    final sync = ref.watch(syncProvider);
    final settings = ref.watch(settingsProvider);
    final animate = !reducedMotion(context);
    final user = session.user;
    final latest = reports.reports.isEmpty ? null : reports.reports.first;
    final news = content.messages.isEmpty ? null : content.messages.first;
    final ad = content.adFor('home');
    if (ad != null) content.adSeen(ad);

    Widget enter(int i, Widget child) => Entrance(enabled: animate, delay: Duration(milliseconds: 90 * i), child: child);

    return RefreshIndicator(
      color: Eco.green,
      onRefresh: () => sync.run(includeFailed: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Row(children: [
            const EcoMark(size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Text(user == null ? context.t('home_hello') : context.t('home_hello_name', {'name': user.name.split(' ').first}),
                  style: EcoText.heading, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            _RoundIcon(key: helpKey, icon: Icons.support_agent_rounded, label: context.t('home_help'), onTap: () => context.push('/assistant')),
            const SizedBox(width: 8),
            _RoundIcon(icon: Icons.tune_rounded, label: context.t('home_settings'), onTap: () => context.push('/settings')),
          ]),
          const SizedBox(height: 14),
          _SyncStrip(online: sync.online, running: sync.running, waiting: reports.waiting),
          const SizedBox(height: 14),
          enter(0, _ReportHero(buttonKey: reportKey, ambient: settings.ambientMotion && animate, onTap: () {
            settings.buzz(strong: true);
            context.push('/report');
          })),
          const SizedBox(height: 18),
          enter(
            1,
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  child: Tile(
                    onTap: () => onOpenTab(1),
                    semanticLabel: context.t('home_my_reports'),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${reports.reports.length}', style: EcoText.number),
                      const SizedBox(height: 4),
                      Text(context.t('home_my_reports'), style: EcoText.label),
                      const SizedBox(height: 8),
                      if (latest != null) StateTag(latest) else Text(context.t('home_no_reports'), style: EcoText.soft),
                    ]),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: (user?.isStaff ?? false)
                      ? Tile(
                          onTap: () => onOpenTab(2),
                          color: Eco.waterSoft,
                          edge: Eco.water,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Icon(Icons.assignment_rounded, size: 38, color: Eco.water),
                            const SizedBox(height: 6),
                            Text(context.t('nav_cases'), style: EcoText.label),
                            const SizedBox(height: 8),
                            Text(user!.roleLabel, style: EcoText.soft),
                          ]),
                        )
                      : Tile(
                          onTap: () => onOpenTab(2),
                          color: Eco.sunSoft,
                          edge: Eco.sun,
                          semanticLabel: context.t('home_points'),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(user == null ? '★' : '${content.balance}', style: EcoText.number),
                            const SizedBox(height: 4),
                            Text(context.t('home_points'), style: EcoText.label),
                            const SizedBox(height: 8),
                            Text(context.t(user == null ? 'home_points_join' : 'home_points_spend'), style: EcoText.soft),
                          ]),
                        ),
                ),
              ]),
            ),
          ),
          if (news != null) ...[
            const SizedBox(height: 18),
            enter(2, _NewsTile(news, onTap: () => onOpenTab(3))),
          ],
          if (ad != null) ...[
            const SizedBox(height: 18),
            enter(3, SponsoredTile(ad)),
          ],
        ],
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: Eco.paper, shape: BoxShape.circle, border: Border.all(color: Eco.lineStrong), boxShadow: const [BoxShadow(color: Eco.lineStrong, offset: Offset(0, 2))]),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: Icon(icon, color: Eco.ink)),
          ),
        ),
      ),
    );
  }
}

/// Says plainly whether the phone is connected and whether anything is still
/// waiting to go, so nobody has to wonder if their report left the phone.
class _SyncStrip extends StatelessWidget {
  const _SyncStrip({required this.online, required this.running, required this.waiting});

  final bool online;
  final bool running;
  final int waiting;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, String text, Color bg, Color fg) = !online
        ? (Icons.cloud_off_rounded, waiting > 0 ? context.t('sync_offline_waiting', {'n': waiting}) : context.t('sync_offline'), Eco.sunSoft, const Color(0xFF5A4100))
        : running
            ? (Icons.sync_rounded, context.t('sync_running'), Eco.waterSoft, const Color(0xFF124A5A))
            : waiting > 0
                ? (Icons.schedule_send_rounded, context.t('sync_waiting_n', {'n': waiting}), Eco.sunSoft, const Color(0xFF5A4100))
                : (Icons.cloud_done_rounded, context.t('sync_ok'), Eco.shootSoft, const Color(0xFF2C5410));
    return Semantics(
      liveRegion: true,
      child: AnimatedContainer(
        duration: Eco.smooth,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Icon(icon, color: fg, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: EcoText.soft.copyWith(color: fg, fontWeight: FontWeight.w700))),
        ]),
      ),
    );
  }
}

class _ReportHero extends StatefulWidget {
  const _ReportHero({required this.buttonKey, required this.ambient, required this.onTap});

  final GlobalKey buttonKey;
  final bool ambient;
  final VoidCallback onTap;

  @override
  State<_ReportHero> createState() => _ReportHeroState();
}

class _ReportHeroState extends State<_ReportHero> with SingleTickerProviderStateMixin {
  late final AnimationController _ripple = AnimationController(vsync: this, duration: const Duration(seconds: 3));
  bool _down = false;

  @override
  void initState() {
    super.initState();
    if (widget.ambient) _ripple.repeat();
  }

  @override
  void didUpdateWidget(_ReportHero old) {
    super.didUpdateWidget(old);
    if (widget.ambient && !_ripple.isAnimating) _ripple.repeat();
    if (!widget.ambient && _ripple.isAnimating) _ripple.stop();
  }

  @override
  void dispose() {
    _ripple.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Eco.ink,
        borderRadius: BorderRadius.circular(Eco.rLarge),
        boxShadow: const [BoxShadow(color: Colors.black, offset: Offset(0, 5))],
      ),
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: RiverPainter(progress: 1, showBuffer: false))),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
          child: Column(children: [
            Text(context.t('home_question'), textAlign: TextAlign.center, style: EcoText.title.copyWith(color: Colors.white)),
            const SizedBox(height: 6),
            Text(context.t('home_question_sub'), textAlign: TextAlign.center, style: EcoText.soft.copyWith(color: const Color(0xFFB9CDBF))),
            const SizedBox(height: 18),
            SizedBox(
              width: 208,
              height: 208,
              child: Stack(alignment: Alignment.center, children: [
                if (widget.ambient)
                  Positioned.fill(child: AnimatedBuilder(animation: _ripple, builder: (_, __) => CustomPaint(painter: RipplePainter(_ripple.value)))),
                Semantics(
                  key: widget.buttonKey,
                  button: true,
                  label: context.t('home_report_semantic'),
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTapDown: (_) => setState(() => _down = true),
                    onTapCancel: () => setState(() => _down = false),
                    onTapUp: (_) => setState(() => _down = false),
                    onTap: widget.onTap,
                    child: AnimatedContainer(
                      duration: Eco.quick,
                      width: 148,
                      height: 148,
                      transform: Matrix4.translationValues(0, _down ? 5 : 0, 0),
                      decoration: BoxDecoration(
                        color: Eco.laterite,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 4),
                        boxShadow: [BoxShadow(color: Eco.lateriteEdge, offset: Offset(0, _down ? 2 : 7))],
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Icon(Icons.photo_camera_rounded, color: Colors.white, size: 54),
                        const SizedBox(height: 4),
                        Text(context.t('home_report'), style: EcoText.label.copyWith(color: Colors.white, fontSize: 18)),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.lock_rounded, color: Eco.shoot, size: 18),
              const SizedBox(width: 8),
              Flexible(child: Text(context.t('home_private'), style: EcoText.soft.copyWith(color: Colors.white))),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _NewsTile extends StatelessWidget {
  const _NewsTile(this.message, {required this.onTap});

  final InboxMessage message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final alert = message.kind == 'alert';
    return Tile(
      onTap: onTap,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(alert ? Icons.warning_rounded : Icons.campaign_rounded, color: alert ? Eco.laterite : Eco.green, size: 30),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(message.title, style: EcoText.label),
            const SizedBox(height: 4),
            Text(message.body, style: EcoText.soft, maxLines: 2, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]),
    );
  }
}

/// A sponsored message. Always labelled, never styled like app content,
/// and never placed inside the reporting flow.
class SponsoredTile extends ConsumerWidget {
  const SponsoredTile(this.ad, {super.key});

  final SponsoredCard ad;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasLink = ad.ctaUrl.startsWith('https://');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(Eco.r), border: Border.all(color: Eco.lineStrong, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${context.t('sponsored')}: ${ad.sponsor}', style: EcoText.soft.copyWith(fontSize: 12.5)),
        const SizedBox(height: 6),
        Text(ad.title, style: EcoText.label),
        if (ad.body.isNotEmpty) ...[const SizedBox(height: 4), Text(ad.body, style: EcoText.soft)],
        if (hasLink) ...[
          const SizedBox(height: 8),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Eco.green, padding: EdgeInsets.zero, minimumSize: const Size(48, 48), alignment: Alignment.centerLeft),
            onPressed: () {
              ref.read(contentProvider).adTapped(ad);
              launchUrl(Uri.parse(ad.ctaUrl), mode: LaunchMode.externalApplication);
            },
            child: Text(ad.ctaLabel.isEmpty ? context.t('sponsored_open') : ad.ctaLabel, style: EcoText.label.copyWith(color: Eco.green)),
          ),
        ],
      ]),
    );
  }
}
