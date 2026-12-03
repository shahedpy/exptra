import 'package:flutter/material.dart';

import '../dashboard/dashboard_page.dart';
import '../accounts/accounts_page.dart';
import '../income_expense/income_expense_page.dart';
import '../lend_borrow/lend_borrow_page.dart';
import '../settings/more_page.dart';

class MainNavigationPage extends StatefulWidget {
  const MainNavigationPage({super.key});

  @override
  State<MainNavigationPage> createState() => _MainNavigationPageState();
}

class _MainNavigationPageState extends State<MainNavigationPage> {
  int _currentIndex = 0;

  static const List<Widget> _pages = [
    DashboardPage(),
    IncomeExpensePage(),
    AccountsPage(),
    LendBorrowPage(),
    MorePage(),
  ];

  static const List<_NavItemData> _navItems = [
    _NavItemData(
      label: 'Dashboard',
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard_rounded,
    ),
    _NavItemData(
      label: 'Inc/Exp',
      icon: Icons.swap_vert_rounded,
      selectedIcon: Icons.swap_vert_rounded,
    ),
    _NavItemData(
      label: 'Accounts',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet_rounded,
    ),
    _NavItemData(
      label: 'Len/Bor',
      icon: Icons.sync_alt_rounded,
      selectedIcon: Icons.sync_alt_rounded,
    ),
    _NavItemData(
      label: 'More',
      icon: Icons.grid_view_outlined,
      selectedIcon: Icons.grid_view_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: _currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _currentIndex != 0) {
          setState(() => _currentIndex = 0);
        }
      },
      child: Scaffold(
        body: IndexedStack(index: _currentIndex, children: _pages),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainer,
            border: Border(
              top: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            child: NavigationBarTheme(
              data: NavigationBarThemeData(
                height: 68,
                indicatorColor: colorScheme.secondaryContainer,
                labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>((
                  states,
                ) {
                  final selected = states.contains(WidgetState.selected);
                  return Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: selected
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  );
                }),
                iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>((
                  states,
                ) {
                  final selected = states.contains(WidgetState.selected);
                  return IconThemeData(
                    color: selected
                        ? colorScheme.onSecondaryContainer
                        : colorScheme.onSurfaceVariant,
                    size: 22,
                  );
                }),
              ),
              child: NavigationBar(
                selectedIndex: _currentIndex,
                onDestinationSelected: (index) =>
                    setState(() => _currentIndex = index),
                backgroundColor: Colors.transparent,
                elevation: 0,
                destinations: _navItems
                    .map(
                      (item) => NavigationDestination(
                        icon: Icon(item.icon),
                        selectedIcon: Icon(item.selectedIcon),
                        label: item.label,
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItemData {
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const _NavItemData({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });
}
