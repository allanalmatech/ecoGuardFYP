import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/strings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/tactile.dart';
import '../../data/content_controller.dart';
import '../../domain/models.dart';
import '../../providers.dart';
import '../auth/auth_sheet.dart';
import '../home/home_tab.dart' show SponsoredTile;

/// Points earned for reports that officers confirm, and what they can be
/// swapped for: shopping vouchers and green technology.
class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final signedIn = ref.watch(sessionProvider).signedIn;
    final content = ref.watch(contentProvider);
    final ad = content.adFor('wallet');
    if (ad != null) content.adSeen(ad);
    final rules = content.pointsRules;

    return RefreshIndicator(
      color: Eco.green,
      onRefresh: () => ref.read(syncProvider).run(),
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
        Text(t('wallet_title'), style: EcoText.title),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: Eco.sun, borderRadius: BorderRadius.circular(Eco.rLarge), boxShadow: const [BoxShadow(color: Eco.sunEdge, offset: Offset(0, 5))]),
          child: signedIn
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('wallet_balance'), style: EcoText.label),
                  const SizedBox(height: 4),
                  // Counts up when the balance changes, so earning feels like something happened.
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: content.balance.toDouble()),
                    duration: const Duration(milliseconds: 800),
                    curve: Eco.curve,
                    builder: (_, v, __) => Text('${v.round()}', style: EcoText.number.copyWith(fontSize: 64), semanticsLabel: '${content.balance}'),
                  ),
                  Text(t('wallet_points'), style: EcoText.body),
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.workspace_premium_rounded, size: 44, color: Eco.ink),
                  const SizedBox(height: 8),
                  Text(t('wallet_join_title'), style: EcoText.title),
                  const SizedBox(height: 6),
                  Text(t('wallet_join_body'), style: EcoText.body),
                  const SizedBox(height: 16),
                  TactileButton(label: t('wallet_join_action'), style: TactileStyle.dark, onPressed: () => showAuthSheet(context, startWithRegister: true)),
                ]),
        ),
        const SizedBox(height: 22),
        Text(t('wallet_how'), style: EcoText.heading),
        const SizedBox(height: 10),
        for (final (key, icon) in const [
          ('report_received', Icons.send_rounded),
          ('report_accepted', Icons.thumb_up_rounded),
          ('report_verified', Icons.fact_check_rounded),
          ('report_resolved', Icons.verified_rounded),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Icon(icon, color: Eco.green),
              const SizedBox(width: 12),
              Expanded(child: Text(t('earn_$key'), style: EcoText.body)),
              Text('+${rules[key] ?? 0}', style: EcoText.label.copyWith(fontFamily: Eco.display, fontSize: 18)),
            ]),
          ),
        const SizedBox(height: 18),
        Text(t('wallet_rewards'), style: EcoText.heading),
        const SizedBox(height: 10),
        if (content.rewards.isEmpty) Text(t('wallet_rewards_empty'), style: EcoText.soft),
        for (final reward in content.rewards) Padding(padding: const EdgeInsets.only(bottom: 12), child: _RewardTile(reward, balance: content.balance, signedIn: signedIn)),
        if (content.redemptions.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(t('wallet_requests'), style: EcoText.heading),
          const SizedBox(height: 10),
          for (final r in content.redemptions) _RedemptionRow(r),
        ],
        if (ad != null) ...[const SizedBox(height: 18), SponsoredTile(ad)],
      ]),
    );
  }
}

class _RewardTile extends ConsumerStatefulWidget {
  const _RewardTile(this.reward, {required this.balance, required this.signedIn});

  final Reward reward;
  final int balance;
  final bool signedIn;

  @override
  ConsumerState<_RewardTile> createState() => _RewardTileState();
}

class _RewardTileState extends ConsumerState<_RewardTile> {
  bool _busy = false;

  Future<void> _redeem() async {
    final t = context.t;
    final reward = widget.reward;
    // Spending points cannot be undone by the user, so confirm first.
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Eco.paper,
        title: Text(t('redeem_confirm_title'), style: EcoText.title),
        content: Text(t('redeem_confirm_body', {'reward': reward.title, 'n': reward.cost}), style: EcoText.body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(t('cancel'))),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(t('redeem_confirm_action'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(contentProvider).redeem(reward);
      if (mounted) showNote(context, context.t('redeem_done'));
    } catch (e) {
      if (mounted) showNote(context, failureText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final reward = widget.reward;
    final missing = reward.cost - widget.balance;
    final green = reward.kind == 'green_tech';
    return Tile(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: green ? Eco.shootSoft : Eco.sunSoft, borderRadius: BorderRadius.circular(14)),
            child: Icon(green ? Icons.solar_power_rounded : Icons.local_mall_rounded, color: Eco.ink),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(reward.title, style: EcoText.label),
              if (reward.description.isNotEmpty) Text(reward.description, style: EcoText.soft),
            ]),
          ),
          const SizedBox(width: 8),
          Tag('${reward.cost}', icon: Icons.star_rounded, color: Eco.sunSoft),
        ]),
        if (widget.signedIn) ...[
          const SizedBox(height: 12),
          if (reward.stock <= 0)
            Text(t('reward_out'), style: EcoText.soft)
          else if (missing > 0) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(value: widget.balance / reward.cost, minHeight: 8, backgroundColor: Eco.line, color: Eco.sun),
            ),
            const SizedBox(height: 6),
            Text(t('reward_need', {'n': missing}), style: EcoText.soft),
          ] else
            TactileButton(label: t('reward_get'), icon: Icons.redeem_rounded, style: TactileStyle.sun, busy: _busy, onPressed: _redeem),
        ],
      ]),
    );
  }
}

class _RedemptionRow extends StatelessWidget {
  const _RedemptionRow(this.item);

  final Redemption item;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final (IconData icon, String label) = switch (item.status) {
      'approved' => (Icons.verified_rounded, t('redeem_approved')),
      'rejected' => (Icons.undo_rounded, t('redeem_rejected')),
      _ => (Icons.hourglass_top_rounded, t('redeem_pending')),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        Icon(icon, color: Eco.green),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.rewardTitle, style: EcoText.label),
            Text(label, style: EcoText.soft),
          ]),
        ),
        if (item.code != null) SelectableText(item.code!, style: EcoText.label.copyWith(fontFamily: Eco.display, letterSpacing: 1)),
      ]),
    );
  }
}
