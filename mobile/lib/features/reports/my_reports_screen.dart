import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/strings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/tactile.dart';
import '../../domain/categories.dart';
import '../../providers.dart';

/// Every report made on this phone, newest first, with its true state.
/// Rows are built lazily and photos are decoded at thumbnail size.
class MyReportsScreen extends ConsumerWidget {
  const MyReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reports = ref.watch(reportsProvider).reports;
    final thumb = ref.watch(servicesProvider).device.thumbDecodeWidth;
    final t = context.t;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: Text(t('reports_title'), style: EcoText.title)),
      Expanded(
        child: reports.isEmpty
            ? EmptyState(icon: Icons.photo_camera_rounded, title: t('reports_empty_title'), body: t('reports_empty_body'))
            : RefreshIndicator(
                color: Eco.green,
                onRefresh: () => ref.read(syncProvider).run(includeFailed: true),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: reports.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, i) {
                    final r = reports[i];
                    final category = ReportCategory.of(r.category ?? r.aiCategory);
                    return Tile(
                      padding: const EdgeInsets.all(12),
                      onTap: () => context.push('/reports/${r.id}'),
                      child: Row(children: [
                        LocalPhoto(r.photoPath, size: 72, decodeWidth: thumb),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Icon(category.icon, size: 20, color: category.tone),
                              const SizedBox(width: 6),
                              Expanded(child: Text(t(category.labelKey), style: EcoText.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                            ]),
                            const SizedBox(height: 4),
                            Text(formatWhen(r.capturedAt), style: EcoText.soft),
                            const SizedBox(height: 8),
                            StateTag(r),
                          ]),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Eco.inkSoft),
                      ]),
                    );
                  },
                ),
              ),
      ),
    ]);
  }
}
