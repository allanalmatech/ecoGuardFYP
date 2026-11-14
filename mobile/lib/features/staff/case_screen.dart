import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/i18n/strings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/tactile.dart';
import '../../domain/categories.dart';
import '../../providers.dart';

/// One case for an officer: evidence, the advisory screening, directions to
/// the site, and the two things done from a phone: a review decision and
/// the finding from a site visit.
class CaseScreen extends ConsumerStatefulWidget {
  const CaseScreen({super.key, required this.caseId});

  final String caseId;

  @override
  ConsumerState<CaseScreen> createState() => _CaseScreenState();
}

class _CaseScreenState extends ConsumerState<CaseScreen> {
  Map<String, dynamic>? _case;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await ref.read(servicesProvider).api.get('/cases/${widget.caseId}');
      if (mounted) setState(() => _case = Map<String, dynamic>.from(data as Map));
    } catch (e) {
      if (mounted) setState(() => _error = failureText(context, e));
    }
  }

  Future<void> _act(Future<dynamic> Function() call, String doneKey) async {
    setState(() => _busy = true);
    try {
      final data = await call();
      if (!mounted) return;
      setState(() => _case = Map<String, dynamic>.from(data as Map));
      showNote(context, context.t(doneKey));
    } catch (e) {
      if (mounted) showNote(context, failureText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _review(String decision) async {
    final note = decision == 'accept' ? '' : await _askNote(context.t('case_reason'));
    if (note == null) return;
    final api = ref.read(servicesProvider).api;
    await _act(() => api.post('/cases/${widget.caseId}/review', {'decision': decision, 'note': note}), 'case_saved');
  }

  Future<String?> _askNote(String title) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Eco.paper,
        title: Text(title, style: EcoText.heading),
        content: TextField(controller: controller, autofocus: true, minLines: 2, maxLines: 5, textCapitalization: TextCapitalization.sentences),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(context.t('cancel'))),
          TextButton(
            onPressed: () {
              if (controller.text.trim().length >= 5) Navigator.pop(dialogContext, controller.text.trim());
            },
            child: Text(context.t('case_save')),
          ),
        ],
      ),
    );
  }

  Future<void> _fileFinding() async {
    final result = await showModalBottomSheet<({bool confirmed, String note, String? photo})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Eco.paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Eco.rLarge))),
      builder: (_) => const _FindingSheet(),
    );
    if (result == null) return;
    final api = ref.read(servicesProvider).api;
    await _act(
      () => api.postForm('/cases/${widget.caseId}/verify', () async {
        final form = FormData.fromMap({'confirmed': result.confirmed.toString(), 'note': result.note});
        final photo = result.photo;
        if (photo != null) {
          form.files.add(MapEntry('photo', await MultipartFile.fromFile(photo, filename: 'site.jpg', contentType: DioMediaType('image', 'jpeg'))));
        }
        return form;
      }),
      'case_finding_filed',
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final c = _case;
    final services = ref.watch(servicesProvider);
    final user = ref.watch(sessionProvider).user;
    final appBar = AppBar(
      title: Text(c == null ? t('cases_title') : '${c['tracking_code']}'),
      leading: IconButton(tooltip: t('back'), icon: const Icon(Icons.arrow_back_rounded), onPressed: () => context.pop()),
    );
    if (c == null) {
      return Scaffold(
        appBar: appBar,
        body: _error == null
            ? const Center(child: CircularProgressIndicator(color: Eco.green))
            : EmptyState(icon: Icons.cloud_off_rounded, title: _error!, action: TactileButton(label: t('report_location_retry'), expand: false, onPressed: _load)),
      );
    }
    final category = ReportCategory.of(c['category'] as String?);
    final photo = (c['evidence'] as List).cast<Map>().where((e) => e['kind'] == 'photo').firstOrNull;
    final status = c['status'] as String;
    final confidence = (c['ai_confidence'] as num?)?.toDouble();
    final canReview = (user?.can('cases.review') ?? false) && (status == 'submitted' || status == 'under_review');
    final canVerify = (user?.can('cases.verify') ?? false) && status == 'assigned' && (c['assigned_to'] == user?.id || (user?.can('cases.assign') ?? false));
    final distance = (c['buffer_distance_m'] as num?)?.round();

    return Scaffold(
      appBar: appBar,
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        if (photo != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(Eco.rLarge),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: Image.network(services.api.absolute(photo['url'] as String), headers: services.api.authHeaders, fit: BoxFit.cover, cacheWidth: 1000,
                  semanticLabel: t('report_photo_semantic'),
                  loadingBuilder: (_, child, progress) => progress == null ? child : Container(color: Eco.line, child: const Center(child: CircularProgressIndicator(color: Eco.green))),
                  errorBuilder: (_, __, ___) => Container(color: Eco.line, child: const Icon(Icons.image_not_supported_rounded, size: 40, color: Eco.inkSoft))),
            ),
          ),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          Tag(t(category.labelKey), icon: category.icon, color: Eco.raised),
          Tag(t('status_$status'), icon: Icons.flag_rounded, color: Eco.waterSoft),
          if (c['priority'] == 'urgent') Tag(t('case_urgent'), icon: Icons.priority_high_rounded, color: Eco.laterite, textColor: Colors.white),
          if (c['in_buffer'] == true && distance != null) Tag(t('case_distance_in', {'n': distance}), color: Eco.lateriteSoft, textColor: Eco.lateriteEdge),
          if (c['in_buffer'] == false && distance != null) Tag(t('case_distance_out', {'n': distance}), color: Eco.raised),
        ]),
        const SizedBox(height: 16),
        TactileButton(
          label: t('case_directions'),
          icon: Icons.directions_rounded,
          style: TactileStyle.plain,
          onPressed: () => launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=${c['lat']},${c['lng']}'), mode: LaunchMode.externalApplication),
        ),
        if ((c['description'] as String? ?? '').isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(t('case_reporter_words'), style: EcoText.heading),
          const SizedBox(height: 6),
          Text(c['description'] as String, style: EcoText.body),
        ],
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Eco.ink, borderRadius: BorderRadius.circular(Eco.r)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('case_ai_title'), style: EcoText.label.copyWith(color: Colors.white)),
            const SizedBox(height: 8),
            Text(
              confidence == null ? t('case_ai_none') : '${t(ReportCategory.of(c['ai_category'] as String?).labelKey)}, ${(confidence * 100).round()}%. ${c['ai_summary'] ?? ''}',
              style: EcoText.body.copyWith(color: Colors.white),
            ),
            const SizedBox(height: 6),
            Text(t('detail_ai_note'), style: EcoText.soft.copyWith(color: const Color(0xFF9FB8AA))),
          ]),
        ),
        const SizedBox(height: 18),
        for (final e in (c['timeline'] as List).cast<Map>())
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(padding: EdgeInsets.only(top: 6), child: Icon(Icons.circle, size: 10, color: Eco.green)),
              const SizedBox(width: 10),
              Expanded(child: Text('${e['actor']}: ${(e['type'] as String).replaceAll('_', ' ')}${(e['note'] as String).isEmpty ? '' : '\n${e['note']}'}', style: EcoText.soft.copyWith(color: Eco.ink))),
            ]),
          ),
        if (!canReview && !canVerify) Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('case_use_portal'), style: EcoText.soft)),
      ]),
      bottomNavigationBar: (!canReview && !canVerify)
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: canVerify
                    ? TactileButton(label: t('case_file_finding'), icon: Icons.fact_check_rounded, busy: _busy, onPressed: _fileFinding)
                    : Row(children: [
                        Expanded(child: TactileButton(label: t('case_reject'), style: TactileStyle.plain, onPressed: _busy ? null : () => _review('reject'))),
                        const SizedBox(width: 12),
                        Expanded(child: TactileButton(label: t('case_accept'), icon: Icons.check_rounded, busy: _busy, onPressed: () => _review('accept'))),
                      ]),
              ),
            ),
    );
  }
}

class _FindingSheet extends StatefulWidget {
  const _FindingSheet();

  @override
  State<_FindingSheet> createState() => _FindingSheetState();
}

class _FindingSheetState extends State<_FindingSheet> {
  bool _confirmed = true;
  String? _photo;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(t('case_file_finding'), style: EcoText.title),
          const SizedBox(height: 14),
          Row(children: [
            for (final (value, label, icon) in [(true, t('finding_confirmed'), Icons.check_circle_rounded), (false, t('finding_not_confirmed'), Icons.cancel_rounded)])
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: value ? 10 : 0),
                  child: Tile(
                    color: _confirmed == value ? Eco.shootSoft : Eco.paper,
                    edge: _confirmed == value ? Eco.green : Eco.line,
                    onTap: () => setState(() => _confirmed = value),
                    child: Column(children: [Icon(icon, color: _confirmed == value ? Eco.green : Eco.inkSoft, size: 30), const SizedBox(height: 6), Text(label, style: EcoText.label, textAlign: TextAlign.center)]),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 16),
          TextField(
            controller: _note,
            minLines: 3,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: t('finding_note'), alignLabelWithHint: true),
          ),
          const SizedBox(height: 12),
          TactileButton(
            label: t(_photo == null ? 'finding_add_photo' : 'finding_photo_added'),
            icon: _photo == null ? Icons.photo_camera_rounded : Icons.check_rounded,
            style: TactileStyle.plain,
            onPressed: () async {
              final shot = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1600, imageQuality: 76);
              if (shot != null && mounted) setState(() => _photo = shot.path);
            },
          ),
          const SizedBox(height: 12),
          TactileButton(
            label: t('finding_submit'),
            icon: Icons.send_rounded,
            onPressed: _note.text.trim().length < 5 ? null : () => Navigator.pop(context, (confirmed: _confirmed, note: _note.text.trim(), photo: _photo)),
          ),
        ]),
      ),
    );
  }
}
