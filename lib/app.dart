import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/api.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'core/widgets.dart';
import 'features/auth/login_screen.dart';
import 'features/budgets/budget_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/expenses/expense_screen.dart';
import 'features/forex_finance/forex_screen.dart';
import 'features/forex_projections/performance_screen.dart';
import 'features/forex_targets/growth_screen.dart';
import 'features/income/income_screen.dart';
import 'features/personal_finance/personal_finance_screen.dart';
import 'features/projects/my_tasks_screen.dart';
import 'features/projects/project_board_screen.dart';
import 'features/projects/project_calendar_screen.dart';
import 'features/projects/project_dashboard_screen.dart';
import 'features/projects/project_reports_screen.dart';
import 'features/projects/project_timeline_screen.dart';
import 'features/projects/project_workspace_screen.dart';
import 'features/reports/reports_screen.dart';
import 'features/savings/savings_screen.dart';
import 'features/settings/settings_screen.dart';

final sessionProvider = ChangeNotifierProvider<Session>((ref) => throw UnimplementedError());
final apiProvider = Provider<Api>((ref) => throw UnimplementedError());

class Destination {
  const Destination(this.label, this.path, this.icon, this.color);
  final String label;
  final String path;
  final IconData icon;
  final Color color;
}

const destinations = [
  Destination('Overview', '/', Icons.space_dashboard_rounded, AppColors.orange),
  Destination('Personal Finance', '/personal-finance', Icons.account_balance_wallet_rounded, AppColors.green),
  Destination('Income', '/income', Icons.payments_rounded, AppColors.green),
  Destination('Expenses', '/expenses', Icons.receipt_long_rounded, AppColors.red),
  Destination('Budgets', '/budgets', Icons.pie_chart_rounded, AppColors.purple),
  Destination('Savings', '/savings', Icons.savings_rounded, AppColors.blue),
  Destination('Forex', '/forex', Icons.candlestick_chart_rounded, AppColors.orange),
  Destination('Growth Plan', '/forex/growth', Icons.flag_rounded, AppColors.purple),
  Destination('Performance', '/forex/performance', Icons.show_chart_rounded, AppColors.blue),
  Destination('Project Management', '/projects', Icons.account_tree_rounded, AppColors.orange),
  Destination('Reports', '/reports', Icons.summarize_rounded, AppColors.black),
  Destination('Settings', '/settings', Icons.settings_rounded, AppColors.muted),
];

class JoelFinanceApp extends ConsumerStatefulWidget {
  const JoelFinanceApp({super.key, required this.session});
  final Session session;

  @override
  ConsumerState<JoelFinanceApp> createState() => _JoelFinanceAppState();
}

class _JoelFinanceAppState extends ConsumerState<JoelFinanceApp> {
  late final GoRouter router;

  @override
  void initState() {
    super.initState();
    router = GoRouter(
      initialLocation: '/',
      refreshListenable: widget.session,
      redirect: (context, state) {
        final loggingIn = state.matchedLocation == '/login';
        if (widget.session.token == null) return loggingIn ? null : '/login';
        if (loggingIn) return '/';
        return null;
      },
      routes: [
        GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
        ShellRoute(
          builder: (_, _, child) => AppShell(child: child),
          routes: [
            GoRoute(path: '/', builder: (_, _) => const DashboardScreen()),
            GoRoute(path: '/personal-finance', builder: (_, _) => const PersonalFinanceScreen()),
            GoRoute(path: '/income', builder: (_, _) => const IncomeScreen()),
            GoRoute(path: '/expenses', builder: (_, _) => const ExpenseScreen()),
            GoRoute(path: '/budgets', builder: (_, _) => const BudgetScreen()),
            GoRoute(path: '/savings', builder: (_, _) => const SavingsScreen()),
            GoRoute(path: '/forex', builder: (_, _) => const ForexScreen()),
            GoRoute(path: '/forex/growth', builder: (_, _) => const GrowthScreen()),
            GoRoute(path: '/forex/performance', builder: (_, _) => const PerformanceScreen()),
            GoRoute(path: '/projects', builder: (_, _) => const ProjectDashboardScreen()),
            GoRoute(path: '/projects/board', builder: (_, _) => const ProjectBoardScreen()),
            GoRoute(path: '/projects/tasks', builder: (_, _) => const MyTasksScreen()),
            GoRoute(path: '/projects/calendar', builder: (_, _) => const ProjectCalendarScreen()),
            GoRoute(path: '/projects/timeline', builder: (_, _) => const ProjectTimelineScreen()),
            GoRoute(path: '/projects/reports', builder: (_, _) => const ProjectReportsScreen()),
            GoRoute(path: '/projects/workspace/:id', builder: (_, state) => ProjectWorkspaceScreen(projectId: state.pathParameters['id']!)),
            GoRoute(path: '/reports', builder: (_, _) => const ReportsScreen()),
            GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(sessionProvider);
    final mode = switch (widget.session.theme) {
      'DARK' => ThemeMode.dark,
      'LIGHT' => ThemeMode.light,
      _ => ThemeMode.system,
    };
    return MaterialApp.router(
      title: 'JoelFinance',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: mode,
      routerConfig: router,
      builder: (context, child) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            statusBarBrightness: dark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            systemNavigationBarContrastEnforced: false,
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with WidgetsBindingObserver {
  int unread = 0;
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadNotes();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ref.read(apiProvider).sync();
  }

  Future<void> _loadNotes() async {
    try {
      final data = await ref.read(apiProvider).notifications();
      if (mounted) setState(() => unread = (data['unread'] as num?)?.toInt() ?? 0);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    var current = destinations.indexWhere((item) => item.path == location);
    if (current < 0 && location.startsWith('/projects')) {
      current = destinations.indexWhere((item) => item.path == '/projects');
    }
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 1100;
    final tablet = width >= 720 && width < 1100;
    final session = ref.watch(sessionProvider);
    final pending = session.pendingUploads;
    final note = session.syncNote;
    final body = Column(
      children: [
        _TopBar(unread: unread, onBell: () => context.go('/settings'), onTheme: _toggleTheme),
        if (session.waitingToUpload || (note != null && note.isNotEmpty))
          Material(
            color: session.waitingToUpload ? AppColors.lightOrange : const Color(0xFFFFE4E4),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                session.waitingToUpload
                    ? 'Saved on this device. $pending change${pending == 1 ? '' : 's'} will be backed up when the server can be reached.'
                    : note ?? '',
                softWrap: true,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        Expanded(child: Padding(padding: EdgeInsets.fromLTRB(desktop ? 24 : 12, 8, desktop ? 24 : 12, 12), child: widget.child)),
      ],
    );
    if (desktop || tablet) {
      return Scaffold(
        body: Row(
          children: [
            _SideNav(extended: desktop, current: current),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      key: _scaffoldKey,
      drawer: Drawer(
        backgroundColor: Theme.of(context).brightness == Brightness.dark ? AppColors.black : Colors.white,
        child: _SideNav(extended: true, current: current, inDrawer: true),
      ),
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _bottomIndex(location),
        onDestinationSelected: (index) {
          if (index == 4) {
            _scaffoldKey.currentState?.openDrawer();
            return;
          }
          context.go(['/', '/personal-finance', '/forex', '/reports'][index]);
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.space_dashboard_outlined), selectedIcon: Icon(Icons.space_dashboard_rounded), label: 'Overview'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet_rounded), label: 'Finance'),
          NavigationDestination(icon: Icon(Icons.candlestick_chart_outlined), selectedIcon: Icon(Icons.candlestick_chart_rounded), label: 'Forex'),
          NavigationDestination(icon: Icon(Icons.summarize_outlined), selectedIcon: Icon(Icons.summarize_rounded), label: 'Reports'),
          NavigationDestination(icon: Icon(Icons.menu_rounded), label: 'More'),
        ],
      ),
    );
  }

  Future<void> _toggleTheme() async {
    final session = ref.read(sessionProvider);
    final next = session.theme == 'DARK' ? 'LIGHT' : 'DARK';
    session.applyTheme(next);
    try {
      await ref.read(apiProvider).saveSettings({'theme': next});
    } catch (_) {}
  }

  int _bottomIndex(String location) {
    if (location == '/') return 0;
    if (location.startsWith('/personal') || location == '/income' || location == '/expenses' || location == '/budgets' || location == '/savings') return 1;
    if (location.startsWith('/forex')) return 2;
    if (location == '/reports') return 3;
    return 4;
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.unread, required this.onBell, required this.onTheme});
  final int unread;
  final VoidCallback onBell;
  final VoidCallback onTheme;

  @override
  Widget build(BuildContext context) {
    final mobile = isMobile(context);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 12, 0),
        child: Row(
          children: [
            if (mobile) Builder(builder: (context) => IconButton(onPressed: () => Scaffold.of(context).openDrawer(), icon: const Icon(Icons.menu_rounded))),
            if (mobile) const Flexible(child: BrandLogo(height: 40)),
            const Spacer(),
            IconButton(
              tooltip: Theme.of(context).brightness == Brightness.dark ? 'White theme' : 'Dark theme',
              onPressed: onTheme,
              icon: Icon(Theme.of(context).brightness == Brightness.dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded, color: AppColors.orange),
            ),
            IconButton(
              tooltip: 'Notifications',
              onPressed: onBell,
              icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.notifications_rounded, color: AppColors.orange)),
            ),
          ],
        ),
      ),
    );
  }
}

class _SideNav extends StatelessWidget {
  const _SideNav({required this.extended, required this.current, this.inDrawer = false});
  final bool extended;
  final int current;
  final bool inDrawer;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: inDrawer ? null : (extended ? 248 : 84),
      decoration: BoxDecoration(
        color: dark ? AppColors.black : Colors.white,
        border: Border(right: BorderSide(color: dark ? Colors.white10 : const Color(0xFFE8E8E8))),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: extended ? const BrandLogo(height: 78) : Image.asset('assets/branding/icon.png', width: 56, height: 56, errorBuilder: (context, error, stack) => const Icon(Icons.account_balance_wallet_rounded, color: AppColors.orange, size: 40)),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (var i = 0; i < destinations.length; i++)
                    _NavTile(item: destinations[i], selected: i == current, extended: extended, inDrawer: inDrawer),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({required this.item, required this.selected, required this.extended, required this.inDrawer});
  final Destination item;
  final bool selected;
  final bool extended;
  final bool inDrawer;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final idle = dark ? Colors.white70 : AppColors.black;
    final iconColor = selected ? Colors.white : (item.color == AppColors.black ? idle : item.color);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      child: Material(
        color: selected ? AppColors.orange : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            if (inDrawer) Navigator.pop(context);
            context.go(item.path);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Icon(item.icon, color: iconColor, size: 22),
                if (extended) ...[
                  const SizedBox(width: 12),
                  Expanded(child: Text(item.label, style: TextStyle(color: selected ? Colors.white : idle, fontWeight: FontWeight.w600))),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
