import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/strings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/tactile.dart';
import '../../domain/models.dart';
import '../../providers.dart';

/// News and alerts from the administrators, and updates on the person's own
/// reports. Stored on the phone, so it can be read without a connection.
class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen> {
  /// Ids that were unread when the screen opened, so they stay highlighted
  /// while the person is looking even though they are now marked read.
  late final Set<String> _fresh;

  @override
  void initState() {
    super.initState();
    final content = ref.read(contentProvider);
    _fresh = {for (final m in content.messages) if (!m.read) m.id};
    WidgetsBinding.instance.addPostFrameCallback((_) => content.markInboxRead());
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final messages = ref.watch(contentProvider).messages;
    final staff = ref.watch(sessionProvider).user?.isStaff ?? false;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: Text(t('inbox_title'), style: EcoText.title)),
      Expanded(
        child: messages.isEmpty
            ? EmptyState(icon: Icons.notifications_none_rounded, title: t('inbox_empty_title'), body: t('inbox_empty_body'))
            : RefreshIndicator(
                color: Eco.green,
                onRefresh: () => ref.read(syncProvider).run(),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: messages.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, i) => _MessageTile(messages[i], fresh: _fresh.contains(messages[i].id), staff: staff),
                ),
              ),
      ),
    ]);
  }
}

class _MessageTile extends StatelessWidget {
  const _MessageTile(this.message, {required this.fresh, required this.staff});

  final InboxMessage message;
  final bool fresh;
  final bool staff;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final (IconData icon, Color tone, String kind) = switch (message.kind) {
      'alert' => (Icons.warning_rounded, Eco.laterite, t('inbox_kind_alert')),
      'case' => (Icons.assignment_turned_in_rounded, Eco.water, t('inbox_kind_case')),
      'update' => (Icons.system_update_rounded, Eco.inkSoft, t('inbox_kind_update')),
      _ => (Icons.campaign_rounded, Eco.green, t('inbox_kind_news')),
    };
    final reportId = message.reportId;
    return Tile(
      edge: fresh ? Eco.green : Eco.line,
      onTap: reportId == null ? null : () => context.push(staff ? '/cases/$reportId' : '/reports/$reportId'),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: tone, size: 28),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(kind, style: EcoText.soft.copyWith(fontWeight: FontWeight.w700, color: tone))),
              if (fresh) Tag(t('inbox_new')),
            ]),
            const SizedBox(height: 4),
            Text(message.title, style: EcoText.label),
            const SizedBox(height: 4),
            Text(message.body, style: EcoText.body),
            const SizedBox(height: 6),
            Text(formatWhen(message.at), style: EcoText.soft),
          ]),
        ),
      ]),
    );
  }
}
