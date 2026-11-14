import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/strings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/tactile.dart';
import '../../domain/categories.dart';
import '../../domain/models.dart';
import '../../providers.dart';

/// One report: the photo, what the screening saw, and each step so far.
class ReportDetailScreen extends ConsumerWidget {
  const ReportDetailScreen({super.key, required this.reportId});

  final String reportId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final r = ref.watch(reportsProvider).byId(reportId);
    if (r == null) {
      return Scaffold(appBar: AppBar(), body: EmptyState(icon: Icons.search_off_rounded, title: t('report_missing')));
    }
    final category = ReportCategory.of(r.category ?? r.aiCategory);
    final confidence = r.aiConfidence;
    return Scaffold(
      appBar: AppBar(
        title: Text(r.trackingCode ?? t('sync_waiting')),
        leading: IconButton(tooltip: t('back'), icon: const Icon(Icons.arrow_back_rounded), onPressed: () => context.pop()),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(Eco.rLarge),
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: Image.file(File(r.photoPath), fit: BoxFit.cover, cacheWidth: 900, semanticLabel: t('report_photo_semantic'),
                errorBuilder: (_, __, ___) => Container(color: Eco.line, child: const Icon(Icons.image_not_supported_rounded, size: 40, color: Eco.inkSoft))),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          StateTag(r),
          Tag(t(category.labelKey), icon: category.icon, color: Eco.raised),
          if (r.inBuffer == true) Tag(t('detail_in_buffer'), icon: Icons.priority_high_rounded, color: Eco.lateriteSoft, textColor: Eco.lateriteEdge),
          if (r.inBuffer == false) Tag(t('detail_outside_buffer'), icon: Icons.straighten_rounded, color: Eco.raised),
          if (r.points > 0) Tag(t('detail_points', {'n': r.points}), icon: Icons.star_rounded, color: Eco.sunSoft),
        ]),
        if (r.syncState == SyncState.failed) ...[
          const SizedBox(height: 14),
          Text(failureText(context, r.lastError ?? 'error_generic'), style: EcoText.body),
          const SizedBox(height: 10),
          TactileButton(label: t('sent_retry'), icon: Icons.refresh_rounded, onPressed: () => ref.read(reportsProvider).retry(r)),
        ],
        if (r.description.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(t('detail_your_words'), style: EcoText.heading),
          const SizedBox(height: 6),
          Text(r.description, style: EcoText.body),
        ],
        if (confidence != null && r.aiCategory != null) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Eco.ink, borderRadius: BorderRadius.circular(Eco.r)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.auto_awesome_rounded, color: Eco.shoot),
                const SizedBox(width: 10),
                Expanded(child: Text(t('detail_ai_title'), style: EcoText.label.copyWith(color: Colors.white))),
              ]),
              const SizedBox(height: 10),
              Text(
                t('detail_ai_body', {'what': t(ReportCategory.of(r.aiCategory).labelKey), 'level': t(confidence >= 0.8 ? 'confidence_high' : (confidence >= 0.5 ? 'confidence_medium' : 'confidence_low'))}),
                style: EcoText.body.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 10),
              Semantics(
                label: '${(confidence * 100).round()}%',
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: confidence),
                    duration: const Duration(milliseconds: 700),
                    curve: Eco.curve,
                    builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 10, backgroundColor: Eco.contour, color: confidence >= 0.8 ? Eco.shoot : (confidence >= 0.5 ? Eco.sun : Eco.laterite)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(t('detail_ai_note'), style: EcoText.soft.copyWith(color: const Color(0xFF9FB8AA))),
            ]),
          ),
        ],
        const SizedBox(height: 22),
        Text(t('detail_progress'), style: EcoText.heading),
        const SizedBox(height: 12),
        for (var i = 0; i < r.timeline.length; i++) _TimelineRow(r.timeline[i], last: i == r.timeline.length - 1),
      ]),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow(this.entry, {required this.last});

  final TimelineEntry entry;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final strings = StringsScope.of(context);
    final key = 'status_${entry.type}';
    final title = strings.has(key) ? strings.t(key) : entry.type.replaceAll('_', ' ');
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 28,
          child: Column(children: [
            Container(
              width: 16,
              height: 16,
              margin: const EdgeInsets.only(top: 3),
              decoration: BoxDecoration(color: last ? Eco.green : Eco.paper, shape: BoxShape.circle, border: Border.all(color: Eco.green, width: 3)),
            ),
            if (!last) Expanded(child: Container(width: 3, color: Eco.line)),
          ]),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: EcoText.label),
              Text(formatWhen(entry.at), style: EcoText.soft),
              if (entry.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(entry.note, style: EcoText.body)),
            ]),
          ),
        ),
      ]),
    );
  }
}
