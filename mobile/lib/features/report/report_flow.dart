import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/i18n/strings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/tactile.dart';
import '../../data/background_sync.dart';
import '../../data/location_service.dart';
import '../../data/reports_controller.dart';
import '../../domain/categories.dart';
import '../../providers.dart';
import '../auth/auth_sheet.dart';
import 'voice_note.dart';

/// Reporting, start to finish:
///
///   1. the camera opens straight away (location is fetched meanwhile, silently)
///   2. optional details: what it is, a voice note, a few words
///   3. how to send: without a name, with a phone number, or with an account
///
/// Only the photo and the location are required. Nothing in this flow needs
/// internet; the report is saved on the phone and sent when a connection exists.
class ReportFlow extends ConsumerStatefulWidget {
  const ReportFlow({super.key});

  @override
  ConsumerState<ReportFlow> createState() => _ReportFlowState();
}

enum _SendAs { anonymous, contact, account }

class _ReportFlowState extends ConsumerState<ReportFlow> {
  ReportDraft? _draft;
  Fix? _fix;
  bool _locating = false;
  int _step = 0;
  bool _sending = false;
  _SendAs _sendAs = _SendAs.anonymous;
  final _description = TextEditingController();
  final _contact = TextEditingController();
  String? _contactError;

  @override
  void initState() {
    super.initState();
    _locate();
    WidgetsBinding.instance.addPostFrameCallback((_) => _takePhoto(firstTime: true));
  }

  @override
  void dispose() {
    _description.dispose();
    _contact.dispose();
    super.dispose();
  }

  /// Lets the step widgets below (same file) change this flow's state.
  void update(VoidCallback change) => setState(change);

  Future<void> _locate() async {
    if (_locating) return;
    setState(() => _locating = true);
    final fix = await ref.read(servicesProvider).location.currentFix();
    if (!mounted) return;
    setState(() {
      _fix = fix;
      _locating = false;
      final position = fix.position;
      if (position != null && _draft != null) _attach(position.latitude, position.longitude, position.accuracy);
    });
  }

  void _attach(double lat, double lng, double accuracy) {
    _draft!
      ..lat = lat
      ..lng = lng
      ..accuracyM = accuracy;
  }

  Future<void> _takePhoto({bool firstTime = false}) async {
    final device = ref.read(servicesProvider).device;
    XFile? shot;
    try {
      shot = await ImagePicker().pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: device.photoMaxEdge,
        maxHeight: device.photoMaxEdge,
        imageQuality: device.photoQuality,
      );
    } catch (_) {
      if (mounted) showNote(context, context.t('report_camera_error'));
    }
    if (!mounted) return;
    if (shot == null) {
      // Backed out of the camera without a photo: leave the flow quietly.
      if (firstTime && _draft == null) context.pop();
      return;
    }
    final previous = _draft;
    final draft = ReportDraft(photoPath: shot.path, capturedAt: DateTime.now())
      ..category = previous?.category
      ..voicePath = previous?.voicePath;
    setState(() {
      _draft = draft;
      final position = _fix?.position;
      if (position != null) _attach(position.latitude, position.longitude, position.accuracy);
    });
  }

  Future<void> _send() async {
    final draft = _draft!;
    final services = ref.read(servicesProvider);
    var user = services.session.user;

    if (user == null && _sendAs == _SendAs.contact) {
      final contact = parseContact(_contact.text);
      if (contact == null) {
        setState(() => _contactError = context.t('contact_error'));
        return;
      }
      draft
        ..contactPhone = contact.phone
        ..contactEmail = contact.email;
    }
    if (user == null && _sendAs == _SendAs.account) {
      final signedIn = await showAuthSheet(context, startWithRegister: true);
      if (!signedIn || !mounted) return; // changed their mind: stay here, nothing is lost
      user = services.session.user;
    }

    setState(() => _sending = true);
    draft.description = _description.text;
    try {
      final report = await services.reports.submit(
        draft,
        boundary: services.content.boundary,
        ownerId: (user != null && !user.isStaff) ? user.id : null,
      );
      services.settings.buzz(strong: true);
      services.sync.run(); // not awaited: the confirmation screen appears at once
      BackgroundSync.uploadWhenConnected(); // covers the case where the app is closed before a connection returns
      if (mounted) context.pushReplacement('/sent/${report.id}');
    } catch (_) {
      if (mounted) {
        setState(() => _sending = false);
        showNote(context, context.t('report_save_error'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    final t = context.t;
    if (draft == null) {
      return Scaffold(
        backgroundColor: Eco.ink,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(color: Eco.shoot),
            const SizedBox(height: 16),
            Text(t('report_opening_camera'), style: EcoText.body.copyWith(color: Colors.white)),
          ]),
        ),
      );
    }
    final signedIn = ref.watch(sessionProvider).signedIn;
    final lastStep = _step == 1;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _step = 0);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(t(lastStep ? 'report_step_send' : 'report_step_details')),
          leading: IconButton(
            tooltip: t('back'),
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => _step == 0 ? context.pop() : setState(() => _step = 0),
          ),
          actions: [
            // Position in a real two-step sequence.
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Semantics(
                label: t('report_step_of', {'n': _step + 1, 'total': 2}),
                child: Row(children: [for (var i = 0; i < 2; i++) _StepDot(active: i == _step, done: i < _step)]),
              ),
            ),
          ],
        ),
        body: AnimatedSwitcher(
          duration: Eco.smooth,
          switchInCurve: Eco.curve,
          child: lastStep
              ? _SendStep(key: const ValueKey('send'), state: this, signedIn: signedIn)
              : _DetailsStep(key: const ValueKey('details'), state: this, draft: draft),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: lastStep
                ? TactileButton(label: t('report_send'), icon: Icons.send_rounded, busy: _sending, onPressed: _send)
                : TactileButton(
                    label: t(draft.hasLocation ? 'report_next' : 'report_need_location'),
                    icon: draft.hasLocation ? Icons.arrow_forward_rounded : Icons.location_off_rounded,
                    // Signed-in people skip the "how to send" step: there is nothing to choose.
                    onPressed: !draft.hasLocation ? null : (signedIn ? _send : () => setState(() => _step = 1)),
                    busy: _sending,
                  ),
          ),
        ),
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({required this.active, required this.done});

  final bool active;
  final bool done;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Eco.smooth,
      margin: const EdgeInsets.only(left: 6),
      width: active ? 26 : 10,
      height: 10,
      decoration: BoxDecoration(color: active || done ? Eco.green : Eco.lineStrong, borderRadius: BorderRadius.circular(5)),
    );
  }
}

class _DetailsStep extends StatelessWidget {
  const _DetailsStep({super.key, required this.state, required this.draft});

  final _ReportFlowState state;
  final ReportDraft draft;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Stack(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(Eco.rLarge),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: Image.file(File(draft.photoPath), fit: BoxFit.cover, cacheWidth: 900, semanticLabel: t('report_photo_semantic')),
            ),
          ),
          Positioned(
            right: 12,
            bottom: 12,
            child: TactileButton(label: t('report_retake'), icon: Icons.photo_camera_rounded, style: TactileStyle.plain, expand: false, onPressed: state._takePhoto),
          ),
        ]),
        const SizedBox(height: 12),
        _LocationRow(state: state, hasLocation: draft.hasLocation),
        const SizedBox(height: 22),
        Text(t('report_what'), style: EcoText.heading),
        const SizedBox(height: 4),
        Text(t('report_what_hint'), style: EcoText.soft),
        const SizedBox(height: 12),
        // Four across; rows grow with the text, so large font sizes never clip.
        LayoutBuilder(
          builder: (context, box) => Wrap(
            spacing: 10,
            runSpacing: 14,
            children: [
              for (final c in ReportCategory.all)
                SizedBox(
                  width: (box.maxWidth - 30) / 4,
                  child: _CategoryChoice(
                    category: c,
                    selected: draft.category == c.key,
                    onTap: () => state.update(() => draft.category = draft.category == c.key ? null : c.key),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Text(t('report_more'), style: EcoText.heading),
        const SizedBox(height: 12),
        VoiceNote(onChanged: (path) => draft.voicePath = path),
        const SizedBox(height: 12),
        TextField(
          controller: state._description,
          minLines: 2,
          maxLines: 5,
          maxLength: 500,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: t('report_describe'), alignLabelWithHint: true),
        ),
      ],
    );
  }
}

/// The reporter never sees coordinates: only whether location is attached,
/// and one button to fix it when it is not.
class _LocationRow extends StatelessWidget {
  const _LocationRow({required this.state, required this.hasLocation});

  final _ReportFlowState state;
  final bool hasLocation;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    if (hasLocation) {
      return Semantics(
        liveRegion: true,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.85, end: 1),
          duration: Eco.smooth,
          curve: Curves.easeOutBack,
          builder: (_, scale, child) => Transform.scale(scale: scale, alignment: Alignment.centerLeft, child: child),
          child: Tag(t('report_location_ok'), icon: Icons.location_on_rounded),
        ),
      );
    }
    if (state._locating) {
      return Row(children: [
        const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 3, color: Eco.water)),
        const SizedBox(width: 12),
        Expanded(child: Text(t('report_location_finding'), style: EcoText.soft)),
      ]);
    }
    final status = state._fix?.status ?? FixStatus.unavailable;
    final needsSettings = status == FixStatus.serviceOff || status == FixStatus.deniedForever;
    final message = switch (status) {
      FixStatus.serviceOff => t('report_location_off'),
      FixStatus.denied || FixStatus.deniedForever => t('report_location_denied'),
      _ => t('report_location_unavailable'),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Eco.sunSoft, borderRadius: BorderRadius.circular(Eco.r), border: Border.all(color: Eco.sun, width: 1.5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.location_off_rounded, color: Color(0xFF5A4100)),
            const SizedBox(width: 10),
            Expanded(child: Text(message, style: EcoText.body)),
          ]),
          const SizedBox(height: 12),
          TactileButton(
            label: t(needsSettings ? 'report_location_open_settings' : 'report_location_retry'),
            icon: needsSettings ? Icons.settings_rounded : Icons.my_location_rounded,
            style: TactileStyle.sun,
            onPressed: () async {
              if (needsSettings) await state.ref.read(servicesProvider).location.openSettings(status);
              await state._locate();
            },
          ),
        ]),
      ),
    );
  }
}

class _CategoryChoice extends StatelessWidget {
  const _CategoryChoice({required this.category, required this.selected, required this.onTap});

  final ReportCategory category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = context.t(category.labelKey);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Column(children: [
          AnimatedContainer(
            duration: Eco.quick,
            width: 62,
            height: 62,
            transform: Matrix4.translationValues(0, selected ? 3 : 0, 0),
            decoration: BoxDecoration(
              color: selected ? category.tone : Eco.raised,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: selected ? Eco.ink : Eco.lineStrong, width: selected ? 2.5 : 1),
              boxShadow: [BoxShadow(color: selected ? Eco.ink : Eco.lineStrong, offset: Offset(0, selected ? 1 : 4))],
            ),
            child: Stack(children: [
              Center(child: Icon(category.icon, size: 30, color: selected ? Colors.white : category.tone)),
              // A tick as well as the colour change, for people who cannot rely on colour.
              if (selected) const Positioned(right: 3, top: 3, child: Icon(Icons.check_circle_rounded, size: 18, color: Colors.white)),
            ]),
          ),
          const SizedBox(height: 8),
          Text(label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: EcoText.soft.copyWith(fontSize: 12.5, height: 1.15, color: Eco.ink, fontWeight: selected ? FontWeight.w700 : FontWeight.w400)),
        ]),
      ),
    );
  }
}

class _SendStep extends StatelessWidget {
  const _SendStep({super.key, required this.state, required this.signedIn});

  final _ReportFlowState state;
  final bool signedIn;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    Widget option(_SendAs value, IconData icon, String title, String body, {Widget? extra}) {
      final selected = state._sendAs == value;
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Tile(
          color: selected ? Eco.shootSoft : Eco.paper,
          edge: selected ? Eco.green : Eco.line,
          onTap: () => state.update(() => state._sendAs = value),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, size: 32, color: selected ? Eco.green : Eco.inkSoft),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: EcoText.label),
                  const SizedBox(height: 3),
                  Text(body, style: EcoText.soft),
                ]),
              ),
              Semantics(
                selected: selected,
                child: Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: selected ? Eco.green : Eco.lineStrong),
              ),
            ]),
            if (selected && extra != null) ...[const SizedBox(height: 14), extra],
          ]),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(t('send_title'), style: EcoText.title),
        const SizedBox(height: 6),
        Text(t('send_body'), style: EcoText.soft),
        const SizedBox(height: 18),
        option(_SendAs.anonymous, Icons.visibility_off_rounded, t('send_anon_title'), t('send_anon_body')),
        option(
          _SendAs.contact,
          Icons.sms_rounded,
          t('send_contact_title'),
          t('send_contact_body'),
          extra: TextField(
            controller: state._contact,
            keyboardType: TextInputType.emailAddress,
            onChanged: (_) {
              if (state._contactError != null) state.update(() => state._contactError = null);
            },
            decoration: InputDecoration(labelText: t('send_contact_field'), errorText: state._contactError, prefixIcon: const Icon(Icons.phone_android_rounded)),
          ),
        ),
        option(
          _SendAs.account,
          Icons.workspace_premium_rounded,
          t('send_account_title'),
          t('send_account_body'),
          extra: Wrap(spacing: 8, runSpacing: 8, children: [
            Tag(t('send_perk_track'), icon: Icons.timeline_rounded),
            Tag(t('send_perk_points'), icon: Icons.star_rounded, color: Eco.sunSoft),
            Tag(t('send_perk_private'), icon: Icons.lock_rounded, color: Eco.waterSoft),
          ]),
        ),
      ],
    );
  }
}
