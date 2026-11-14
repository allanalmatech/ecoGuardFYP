import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/tactile.dart';
import '../../providers.dart';
import '../auth/auth_sheet.dart';

/// Account, language and comfort settings, grouped so each choice sits with
/// its relatives.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final settings = ref.watch(settingsProvider);
    final session = ref.watch(sessionProvider);
    final user = session.user;

    return Scaffold(
      appBar: AppBar(
        title: Text(t('settings_title')),
        leading: IconButton(tooltip: t('back'), icon: const Icon(Icons.arrow_back_rounded), onPressed: () => context.pop()),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        _Group(title: t('settings_account'), children: [
          if (user == null) ...[
            Text(t('settings_signed_out'), style: EcoText.body),
            const SizedBox(height: 12),
            TactileButton(label: t('settings_sign_in'), icon: Icons.login_rounded, onPressed: () => showAuthSheet(context)),
          ] else ...[
            Row(children: [
              const Icon(Icons.account_circle_rounded, size: 44, color: Eco.green),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(user.name, style: EcoText.label),
                  Text('${user.roleLabel}\n${user.phone ?? user.email ?? ''}', style: EcoText.soft),
                ]),
              ),
            ]),
            if (!user.isStaff && !user.contactVerified) ...[
              const SizedBox(height: 12),
              Text(t('settings_verify_why'), style: EcoText.soft),
              const SizedBox(height: 8),
              TactileButton(label: t('settings_verify'), icon: Icons.verified_user_rounded, style: TactileStyle.sun, onPressed: () => showAuthSheet(context, step: AuthStep.verify)),
            ],
            const SizedBox(height: 12),
            TactileButton(
              label: t('settings_sign_out'),
              icon: Icons.logout_rounded,
              style: TactileStyle.plain,
              onPressed: () async {
                await ref.read(sessionProvider).signOut();
                ref.read(contentProvider).clearWallet();
                if (context.mounted) showNote(context, context.t('settings_signed_out_note'));
              },
            ),
          ],
        ]),
        _Group(title: t('settings_language'), children: [
          for (final entry in AppConfig.supportedLanguages.entries)
            _Choice(label: entry.value, selected: settings.language == entry.key, onTap: () => ref.read(settingsProvider).setLanguage(entry.key)),
        ]),
        _Group(title: t('settings_comfort'), children: [
          _Switch(icon: Icons.format_size_rounded, label: t('settings_large_text'), hint: t('settings_large_text_hint'), value: settings.largeText, onChanged: settings.setLargeText),
          _Switch(icon: Icons.contrast_rounded, label: t('settings_contrast'), hint: t('settings_contrast_hint'), value: settings.highContrast, onChanged: settings.setHighContrast),
          _Switch(icon: Icons.motion_photos_off_rounded, label: t('settings_motion'), hint: t('settings_motion_hint'), value: settings.reduceMotion, onChanged: settings.setReduceMotion),
          _Switch(icon: Icons.vibration_rounded, label: t('settings_vibrate'), hint: t('settings_vibrate_hint'), value: settings.vibrate, onChanged: settings.setVibrate),
        ]),
        _Group(title: t('settings_help'), children: [
          TactileButton(
            label: t('settings_tour'),
            icon: Icons.explore_rounded,
            style: TactileStyle.plain,
            onPressed: () {
              context.go('/home');
              ref.read(settingsProvider).setTutorialSeen(false);
            },
          ),
          const SizedBox(height: 10),
          TactileButton(label: t('settings_guide'), icon: Icons.support_agent_rounded, style: TactileStyle.plain, onPressed: () => context.push('/assistant')),
        ]),
        const SizedBox(height: 8),
        Center(child: Text('EcoGuard 2.0.0', style: EcoText.soft)),
      ]),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(header: true, child: Text(title, style: EcoText.heading)),
        const SizedBox(height: 10),
        Tile(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
      ]),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Eco.touch),
          child: Row(children: [
            Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: selected ? Eco.green : Eco.inkSoft),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: EcoText.body.copyWith(fontWeight: selected ? FontWeight.w700 : FontWeight.w400))),
          ]),
        ),
      ),
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch({required this.icon, required this.label, required this.hint, required this.value, required this.onChanged});

  final IconData icon;
  final String label;
  final String hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Eco.touch),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Icon(icon, color: Eco.green),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: EcoText.body.copyWith(fontWeight: FontWeight.w700)),
                  Text(hint, style: EcoText.soft),
                ]),
              ),
              Switch(value: value, onChanged: onChanged, activeTrackColor: Eco.green),
            ]),
          ),
        ),
      ),
    );
  }
}
