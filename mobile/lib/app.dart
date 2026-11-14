import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/i18n/strings.dart';
import 'core/theme/app_theme.dart';
import 'features/assistant/assistant_screen.dart';
import 'features/home/home_shell.dart';
import 'features/onboarding/welcome_screen.dart';
import 'features/report/report_flow.dart';
import 'features/report/sent_screen.dart';
import 'features/reports/report_detail_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/splash/splash_screen.dart';
import 'features/staff/case_screen.dart';
import 'providers.dart';

/// Routes. Screens are only built when visited, so unused parts of the app
/// cost no memory.
final _router = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (_, __) => const SplashScreen()),
    GoRoute(path: '/welcome', builder: (_, __) => const WelcomeScreen()),
    GoRoute(path: '/home', builder: (_, __) => const HomeShell()),
    GoRoute(path: '/report', builder: (_, __) => const ReportFlow()),
    GoRoute(path: '/sent/:id', builder: (_, state) => SentScreen(reportId: state.pathParameters['id']!)),
    GoRoute(path: '/reports/:id', builder: (_, state) => ReportDetailScreen(reportId: state.pathParameters['id']!)),
    GoRoute(path: '/cases/:id', builder: (_, state) => CaseScreen(caseId: state.pathParameters['id']!)),
    GoRoute(path: '/assistant', builder: (_, __) => const AssistantScreen()),
    GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
  ],
);

class EcoGuardApp extends ConsumerWidget {
  const EcoGuardApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return StringsScope(
      strings: settings.strings,
      child: MaterialApp.router(
        title: 'EcoGuard',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(highContrast: settings.highContrast),
        routerConfig: _router,
        builder: (context, child) {
          final media = MediaQuery.of(context);
          // Respect the phone's own text size, add the in-app "larger text"
          // step, and cap the total so layouts stay usable.
          final system = media.textScaler.scale(1);
          final scale = (system * (settings.largeText ? 1.2 : 1.0)).clamp(0.9, 1.8);
          return MediaQuery(
            data: media.copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: media.disableAnimations || settings.reduceMotion,
            ),
            child: child ?? const SizedBox.shrink(),
          );
        },
      ),
    );
  }
}

/// True when decorative motion should be skipped (system or in-app setting).
bool reducedMotion(BuildContext context) => MediaQuery.disableAnimationsOf(context);
