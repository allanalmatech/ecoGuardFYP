import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/river_art.dart';
import '../../core/widgets/tactile.dart';
import '../../providers.dart';

/// First launch only: pick a language. Nothing else is asked; no account,
/// no forms. The tour of the home screen follows.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  late String _code = ref.read(settingsProvider).language;

  Future<void> _pick(String code) async {
    setState(() => _code = code);
    // Switch at once so the person sees the screen in the language they tapped.
    await ref.read(servicesProvider).strings.load(code);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Eco.ink,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const EcoMark(size: 60),
            const SizedBox(height: 24),
            Text(context.t('welcome_title'), style: EcoText.hero.copyWith(color: Colors.white)),
            const SizedBox(height: 10),
            Text(context.t('welcome_body'), style: EcoText.body.copyWith(color: const Color(0xFFB9CDBF))),
            const SizedBox(height: 28),
            Expanded(
              child: ListView(children: [
                for (final entry in AppConfig.supportedLanguages.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Tile(
                      color: _code == entry.key ? Eco.shootSoft : Eco.paper,
                      edge: _code == entry.key ? Eco.shoot : Eco.line,
                      onTap: () => _pick(entry.key),
                      semanticLabel: entry.value,
                      child: Row(children: [
                        Icon(_code == entry.key ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                            color: _code == entry.key ? Eco.green : Eco.inkSoft, size: 28),
                        const SizedBox(width: 14),
                        Text(entry.value, style: EcoText.heading),
                      ]),
                    ),
                  ),
              ]),
            ),
            TactileButton(
              label: context.t('welcome_continue'),
              icon: Icons.arrow_forward_rounded,
              style: TactileStyle.sun,
              onPressed: () async {
                await ref.read(settingsProvider).setLanguage(_code);
                if (context.mounted) context.go('/home');
              },
            ),
          ]),
        ),
      ),
    );
  }
}
