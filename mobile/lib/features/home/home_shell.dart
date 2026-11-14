import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/strings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/coach_marks.dart';
import '../../providers.dart';
import '../inbox/inbox_screen.dart';
import '../reports/my_reports_screen.dart';
import '../staff/cases_screen.dart';
import '../wallet/wallet_screen.dart';
import 'home_tab.dart';

/// The frame around the four main areas. Only the visible tab is built.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _tab = 0;
  final _reportKey = GlobalKey();
  final _reportsTabKey = GlobalKey();
  final _thirdTabKey = GlobalKey();
  final _helpKey = GlobalKey();
  OverlayEntry? _tour;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !ref.read(settingsProvider).tutorialSeen) startTour();
    });
  }

  /// Also called from Settings ("Show me around again").
  void startTour() {
    setState(() => _tab = 0);
    // Wait for the entrance animation so the highlighted controls are in place.
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tour != null) return;
      _tour = CoachMarks.show(
        context,
        [
          CoachStep(target: _reportKey, titleKey: 'tour_report_title', bodyKey: 'tour_report_body'),
          CoachStep(target: _reportsTabKey, titleKey: 'tour_reports_title', bodyKey: 'tour_reports_body'),
          CoachStep(target: _thirdTabKey, titleKey: 'tour_wallet_title', bodyKey: 'tour_wallet_body'),
          CoachStep(target: _helpKey, titleKey: 'tour_help_title', bodyKey: 'tour_help_body'),
        ],
        () {
          _tour = null;
          ref.read(settingsProvider).setTutorialSeen(true);
        },
      );
    });
  }

  @override
  void dispose() {
    _tour?.remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // "Show me around again" in Settings clears the flag; start the tour when it does.
    ref.listen(settingsProvider, (_, next) {
      if (!next.tutorialSeen && _tour == null) startTour();
    });
    final staff = ref.watch(sessionProvider).user?.isStaff ?? false;
    final unread = ref.watch(contentProvider).unread;
    final waiting = ref.watch(reportsProvider).waiting;

    final body = switch (_tab) {
      0 => HomeTab(reportKey: _reportKey, helpKey: _helpKey, onOpenTab: (i) => setState(() => _tab = i)),
      1 => const MyReportsScreen(),
      2 => staff ? const CasesScreen() : const WalletScreen(),
      _ => const InboxScreen(),
    };

    return Scaffold(
      body: SafeArea(bottom: false, child: AnimatedSwitcher(duration: Eco.quick, child: KeyedSubtree(key: ValueKey(_tab), child: body))),
      bottomNavigationBar: _NavBar(
        index: _tab,
        onTap: (i) {
          ref.read(settingsProvider).buzz();
          setState(() => _tab = i);
        },
        items: [
          _NavItem(Icons.home_rounded, context.t('nav_home')),
          _NavItem(Icons.photo_library_rounded, context.t('nav_reports'), key: _reportsTabKey, badge: waiting),
          staff
              ? _NavItem(Icons.assignment_rounded, context.t('nav_cases'), key: _thirdTabKey)
              : _NavItem(Icons.account_balance_wallet_rounded, context.t('nav_wallet'), key: _thirdTabKey),
          _NavItem(Icons.notifications_rounded, context.t('nav_inbox'), badge: unread),
        ],
      ),
      floatingActionButton: _tab == 0
          ? null
          : FloatingActionButton.extended(
              onPressed: () => context.push('/report'),
              backgroundColor: Eco.laterite,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.photo_camera_rounded),
              label: Text(context.t('home_report')),
            ),
    );
  }
}

class _NavItem {
  const _NavItem(this.icon, this.label, {this.key, this.badge = 0});

  final IconData icon;
  final String label;
  final Key? key;
  final int badge;
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.index, required this.onTap, required this.items});

  final int index;
  final ValueChanged<int> onTap;
  final List<_NavItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(color: Eco.ink, border: Border(top: BorderSide(color: Eco.contour, width: 2))),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Row(children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: Semantics(
                  key: items[i].key,
                  selected: i == index,
                  button: true,
                  label: items[i].badge > 0 ? '${items[i].label}, ${items[i].badge}' : items[i].label,
                  excludeSemantics: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => onTap(i),
                    child: AnimatedContainer(
                      duration: Eco.smooth,
                      curve: Eco.curve,
                      constraints: const BoxConstraints(minHeight: Eco.touch),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        color: i == index ? Eco.paper : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: i == index ? const [BoxShadow(color: Colors.black, offset: Offset(0, 3))] : null,
                      ),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Stack(clipBehavior: Clip.none, children: [
                          Icon(items[i].icon, color: i == index ? Eco.ink : const Color(0xFFC9D8CD), size: 26),
                          if (items[i].badge > 0)
                            Positioned(
                              right: -10,
                              top: -4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(color: Eco.laterite, borderRadius: BorderRadius.circular(10)),
                                child: Text('${items[i].badge}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                              ),
                            ),
                        ]),
                        const SizedBox(height: 3),
                        Text(items[i].label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontFamily: Eco.body, fontSize: 12.5, fontWeight: FontWeight.w700, color: i == index ? Eco.ink : const Color(0xFFC9D8CD))),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
