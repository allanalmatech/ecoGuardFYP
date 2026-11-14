import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/strings.dart';
import '../../core/net/api_client.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/tactile.dart';
import '../../domain/categories.dart';
import '../../providers.dart';

/// Officers' pocket view: the cases they need to act on while in the field.
/// The last list fetched is kept on the phone, so it can be read at a site
/// with no signal. The web portal remains the full workspace.
class CasesScreen extends ConsumerStatefulWidget {
  const CasesScreen({super.key});

  @override
  ConsumerState<CasesScreen> createState() => _CasesScreenState();
}

class _CasesScreenState extends ConsumerState<CasesScreen> {
  List<Map<String, dynamic>> _cases = [];
  bool _loading = true;
  bool _stale = false;
  late bool _mine;

  @override
  void initState() {
    super.initState();
    final user = ref.read(sessionProvider).user;
    _mine = user?.can('cases.verify') ?? false;
    _load();
  }

  String get _cacheKey => _mine ? 'staff_cases_mine' : 'staff_cases_waiting';

  Future<void> _load() async {
    final services = ref.read(servicesProvider);
    setState(() => _loading = true);
    try {
      final data = await services.api.get('/cases', query: _mine ? {'mine': true, 'status': 'assigned'} : {'status': 'submitted,under_review'});
      final list = [for (final c in data['cases'] as List) Map<String, dynamic>.from(c as Map)];
      await services.db.putJson(_cacheKey, list);
      if (mounted) setState(() { _cases = list; _stale = false; });
    } on ApiFailure {
      final cached = await services.db.getJson(_cacheKey);
      if (mounted) {
        setState(() {
          _cases = cached is List ? [for (final c in cached) Map<String, dynamic>.from(c as Map)] : [];
          _stale = true;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final user = ref.watch(sessionProvider).user;
    final api = ref.watch(servicesProvider).api;
    final thumb = ref.watch(servicesProvider).device.thumbDecodeWidth;
    final canBoth = (user?.can('cases.verify') ?? false) && (user?.can('cases.read') ?? false);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: Text(t('cases_title'), style: EcoText.title)),
      if (canBoth)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(children: [
            for (final (mine, label) in [(true, t('cases_mine')), (false, t('cases_waiting'))])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(label),
                  selected: _mine == mine,
                  selectedColor: Eco.shootSoft,
                  onSelected: (_) {
                    setState(() => _mine = mine);
                    _load();
                  },
                ),
              ),
          ]),
        ),
      if (_stale) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Tag(t('cases_offline'), icon: Icons.cloud_off_rounded, color: Eco.sunSoft)),
      Expanded(
        child: _loading && _cases.isEmpty
            ? const Center(child: CircularProgressIndicator(color: Eco.green))
            : _cases.isEmpty
                ? EmptyState(icon: Icons.task_alt_rounded, title: t('cases_empty_title'), body: t('cases_empty_body'))
                : RefreshIndicator(
                    color: Eco.green,
                    onRefresh: _load,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      itemCount: _cases.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, i) {
                        final c = _cases[i];
                        final category = ReportCategory.of(c['category'] as String?);
                        final thumbUrl = c['thumb_url'] as String?;
                        return Tile(
                          padding: const EdgeInsets.all(12),
                          onTap: () async {
                            await context.push('/cases/${c['id']}');
                            _load();
                          },
                          child: Row(children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: thumbUrl == null
                                  ? Container(width: 72, height: 72, color: Eco.line)
                                  : Image.network(api.absolute(thumbUrl), headers: api.authHeaders, width: 72, height: 72, fit: BoxFit.cover, cacheWidth: thumb, excludeFromSemantics: true,
                                      errorBuilder: (_, __, ___) => Container(width: 72, height: 72, color: Eco.line, child: Icon(category.icon, color: category.tone))),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(t(category.labelKey), style: EcoText.label),
                                Text('${c['tracking_code']}', style: EcoText.soft),
                                const SizedBox(height: 6),
                                Wrap(spacing: 6, runSpacing: 6, children: [
                                  if (c['priority'] == 'urgent') Tag(t('case_urgent'), icon: Icons.priority_high_rounded, color: Eco.laterite, textColor: Colors.white),
                                  if (c['in_buffer'] == true) Tag(t('detail_in_buffer'), color: Eco.lateriteSoft, textColor: Eco.lateriteEdge),
                                ]),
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
