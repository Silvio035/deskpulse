import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../charts/charts_screen.dart';
import '../claude/claude_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../settings/settings_screen.dart';

enum AppTab {
  dashboard('Dashboard', Icons.space_dashboard_outlined, Icons.space_dashboard),
  charts('Charts', Icons.show_chart, Icons.insights),
  claude('Claude AI', Icons.auto_awesome_outlined, Icons.auto_awesome),
  settings('Settings', Icons.tune_outlined, Icons.tune);

  const AppTab(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class NavController extends Notifier<AppTab> {
  @override
  AppTab build() => AppTab.dashboard;
  void go(AppTab tab) => state = tab;
}

final navProvider = NotifierProvider<NavController, AppTab>(NavController.new);

/// Bottom navigation shell. An [IndexedStack] keeps every tab alive, so
/// scroll positions and selections survive switching tabs.
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  static const _pages = [DashboardScreen(), ChartsScreen(), ClaudeScreen(), SettingsScreen()];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(navProvider);
    final p = context.dp;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(index: tab.index, children: _pages),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: p.surface,
          border: Border(top: BorderSide(color: p.cardBorder)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 62,
            child: Row(
              children: [
                for (final t in AppTab.values)
                  Expanded(
                    child: _NavItem(
                      tab: t,
                      selected: t == tab,
                      onTap: () => ref.read(navProvider.notifier).go(t),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.tab, required this.selected, required this.onTap});
  final AppTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    final color = selected ? p.primary : p.textSecondary;
    return InkResponse(
      onTap: onTap,
      radius: 40,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: selected ? p.primary.withValues(alpha: 0.16) : Colors.transparent,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Icon(selected ? tab.selectedIcon : tab.icon, color: color, size: 22),
          ),
          const SizedBox(height: 3),
          Text(
            tab.label,
            style: TextStyle(
              fontSize: 11,
              color: color,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}
