import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../core/routes/app_routes.dart';
import '../accounts/transfer_page.dart';
import '../income_expense/expense_controller.dart';
import '../income_expense/income_controller.dart';
import '../lend_borrow/lend_borrow_controller.dart';
import 'dashboard_controller.dart';
import 'dashboard_summary.dart';
import 'dashboard_activity.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final _activityKey = GlobalKey();
  late final DashboardController controller;

  @override
  void initState() {
    super.initState();
    controller = Get.isRegistered<DashboardController>()
        ? Get.find<DashboardController>()
        : Get.put(DashboardController());
  }

  void _showActivity(DashboardTransactionTab tab) {
    controller.selectTab(tab, currentMonthOnly: true);
    final context = _activityKey.currentContext;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 300),
      );
    }
  }

  void _openQuickAddSheet() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'New Transaction',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _QuickAddTile(
                icon: Icons.remove_circle_outline_rounded,
                iconBg: scheme.errorContainer,
                iconFg: scheme.onErrorContainer,
                title: 'Add Expense',
                subtitle: 'Record money spent',
                onTap: () {
                  Navigator.pop(sheetContext);
                  Get.toNamed(AppRoutes.addExpense);
                },
              ),
              _QuickAddTile(
                icon: Icons.add_circle_outline_rounded,
                iconBg: scheme.primaryContainer,
                iconFg: scheme.onPrimaryContainer,
                title: 'Add Income',
                subtitle: 'Record money received',
                onTap: () {
                  Navigator.pop(sheetContext);
                  Get.toNamed(AppRoutes.addIncome);
                },
              ),
              _QuickAddTile(
                icon: Icons.swap_horiz_rounded,
                iconBg: scheme.secondaryContainer,
                iconFg: scheme.onSecondaryContainer,
                title: 'Transfer Money',
                subtitle: 'Move funds between your accounts',
                onTap: () {
                  Navigator.pop(sheetContext);
                  Get.to(() => const TransferPage());
                },
              ),
              _QuickAddTile(
                icon: Icons.call_made_rounded,
                iconBg: scheme.tertiaryContainer,
                iconFg: scheme.onTertiaryContainer,
                title: 'Add Lend',
                subtitle: 'Money you gave to someone',
                onTap: () {
                  Navigator.pop(sheetContext);
                  Get.toNamed(AppRoutes.addLend);
                },
              ),
              _QuickAddTile(
                icon: Icons.call_received_rounded,
                iconBg: scheme.tertiaryContainer,
                iconFg: scheme.onTertiaryContainer,
                title: 'Add Borrow',
                subtitle: 'Money you borrowed from someone',
                onTap: () {
                  Navigator.pop(sheetContext);
                  Get.toNamed(AppRoutes.addBorrow);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'EXPTRA',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                DateFormat('MMMM yyyy').format(now),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'dashboard_add_fab',
        tooltip: 'Add transaction',
        onPressed: _openQuickAddSheet,
        child: const Icon(Icons.add_rounded),
      ),
      body: Obx(() {
        final calc = controller.calculator;
        if (calc == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final position = calc.position();
        final month = controller.currentMonth(now)!;
        // These reads keep the activity list in sync with edits made in existing forms.
        final incomeCount = Get.find<IncomeController>().incomes.length;
        final expenseCount = Get.find<ExpenseController>().expenses.length;
        final lendCount = Get.find<LendBorrowController>().lends.length;
        final borrowCount = Get.find<LendBorrowController>().borrows.length;
        final hasEntries =
            incomeCount +
                expenseCount +
                lendCount +
                borrowCount +
                calc.transfers.length >
            0;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DashboardHeroCard(
                position: position,
                month: month,
                onIncome: () => _showActivity(DashboardTransactionTab.income),
                onExpense: () => _showActivity(DashboardTransactionTab.expense),
              ),
              const SizedBox(height: 20),
              RecentActivity(
                key: _activityKey,
                controller: controller,
                hasEntries: hasEntries,
              ),
            ],
          ),
        );
      }),
    );
  }
}

class _QuickAddTile extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _QuickAddTile({
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: CircleAvatar(
        backgroundColor: iconBg,
        child: Icon(icon, color: iconFg, size: 20),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}
