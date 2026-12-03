import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/utils/helpers.dart';
import '../../core/widgets/app_ui.dart';
import '../../data/services/financial_calculator.dart';
import 'account_controller.dart';
import 'account_detail_page.dart';
import 'comparison_page.dart';
import 'financial_history_page.dart';

class FinancialReportsPage extends StatelessWidget {
  const FinancialReportsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Financial Reports')),
    body: Obx(() {
      final calc = Get.find<AccountController>().calculator.value;
      if (calc == null) return const Center(child: CircularProgressIndicator());
      final accounts = calc.accounts.where((a) => !a.isDeleted).toList();
      final institutions = <String, int>{};
      final allocation = <String, int>{};
      for (final a in accounts) {
        final value = calc.balanceOf(a);
        final institution = a.institutionName.isEmpty
            ? 'Other'
            : a.institutionName;
        institutions.update(
          institution,
          (v) => v + value,
          ifAbsent: () => value,
        );
        allocation.update(
          calc.typeNameOf(a),
          (v) => v + value,
          ifAbsent: () => value,
        );
      }
      final receivables = calc.lends.where(
        (l) => !l.isDeleted && calc.outstandingLend(l) > 0,
      );
      final payables = calc.borrows.where(
        (b) => !b.isDeleted && calc.outstandingBorrow(b) > 0,
      );
      final now = DateTime.now();
      final allDates = [
        ...calc.incomes.where((e) => !e.isDeleted).map((e) => e.incomeDate),
        ...calc.expenses.where((e) => !e.isDeleted).map((e) => e.expenseDate),
        ...calc.transfers.where((e) => !e.isDeleted).map((e) => e.transferDate),
        ...calc.lends.where((e) => !e.isDeleted).map((e) => e.lendDate),
        ...calc.borrows.where((e) => !e.isDeleted).map((e) => e.borrowDate),
        ...calc.lendRepayments
            .where((e) => !e.isDeleted)
            .map((e) => e.repaymentDate),
        ...calc.borrowRepayments
            .where((e) => !e.isDeleted)
            .map((e) => e.repaymentDate),
        ...calc.adjustments.where((e) => !e.isDeleted).map((e) => e.date),
      ];
      final oldest = allDates.isEmpty
          ? now
          : allDates.reduce((a, b) => a.isBefore(b) ? a : b);
      final oldestMonth = DateTime(oldest.year, oldest.month, 1);
      final currentMonth = DateTime(now.year, now.month, 1);
      int monthCount =
          (currentMonth.year - oldestMonth.year) * 12 +
          (currentMonth.month - oldestMonth.month) +
          1;
      if (monthCount < 1) monthCount = 1;
      if (monthCount > 12) monthCount = 12;

      final months = List.generate(
        monthCount,
        (i) => DateTime(now.year, now.month - i, 1),
      );
      final scheme = Theme.of(context).colorScheme;
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Card(
            color: scheme.surfaceContainerLow,
            elevation: 0,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.compare_arrows, color: scheme.primary),
                  title: const Text('Balance change between dates'),
                  subtitle: const Text('Compare net worth across two dates'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Get.to(() => const ComparisonPage()),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(Icons.search_rounded, color: scheme.primary),
                  title: const Text('Search financial history'),
                  subtitle: const Text('Filter by account, type, person or amount'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Get.to(() => const FinancialHistoryPage()),
                ),
              ],
            ),
          ),
          if (accounts.isEmpty) ...[
            const SizedBox(height: 16),
            const AppEmptyState(
              icon: Icons.account_balance_wallet_outlined,
              title: 'No accounts yet',
              message: 'Add an account to see balances and asset allocation.',
            ),
          ] else ...[
            _title(context, 'Account balances'),
            _card(
              context,
              [
                for (final a in accounts)
                  AppFinancialListRow(
                    title: a.name,
                    subtitle: a.institutionName.isEmpty ? null : a.institutionName,
                    amount: _money(calc.balanceOf(a)),
                    onTap: () => Get.to(() => AccountDetailPage(accountId: a.id)),
                  ),
              ],
            ),
            _title(context, 'Bank balances'),
            _card(
              context,
              [
                for (final entry in institutions.entries)
                  AppFinancialListRow(
                    title: entry.key,
                    amount: _money(entry.value),
                  ),
              ],
            ),
            _title(context, 'Asset allocation'),
            _card(
              context,
              [
                for (final entry in allocation.entries)
                  AppFinancialListRow(
                    title: entry.key,
                    amount: _money(entry.value),
                  ),
              ],
            ),
          ],
          _title(context, 'Money to receive'),
          if (receivables.isEmpty)
            const AppEmptyState(
              icon: Icons.call_received_rounded,
              title: 'No outstanding receivables',
              message: 'No one currently owes you money.',
            )
          else
            _card(
              context,
              [
                for (final l in receivables)
                  AppFinancialListRow(
                    title: l.personName,
                    amount: _money(calc.outstandingLend(l)),
                  ),
              ],
            ),
          _title(context, 'Money to pay'),
          if (payables.isEmpty)
            const AppEmptyState(
              icon: Icons.call_made_rounded,
              title: 'No outstanding payables',
              message: 'You have no unpaid borrowings.',
            )
          else
            _card(
              context,
              [
                for (final b in payables)
                  AppFinancialListRow(
                    title: b.personName,
                    amount: _money(calc.outstandingBorrow(b)),
                  ),
              ],
            ),
          _title(context, 'Monthly income / expense / net cash flow'),
          _card(
            context,
            [
              for (final month in months)
                Builder(
                  builder: (context) {
                    final end = DateTime(month.year, month.month + 1, 0);
                    final start = month.subtract(const Duration(days: 1));
                    final c = calc.compare(start, end.isAfter(now) ? now : end);
                    return AppFinancialListRow(
                      title: DateHelper.formatMonthYear(month),
                      subtitle:
                          'Income ${CurrencyHelper.formatAmount(Money.bdt(c.income))}  •  '
                          'Expense ${CurrencyHelper.formatAmount(Money.bdt(c.expense))}',
                      amount: CurrencyHelper.formatSignedAmount(
                        Money.bdt(c.netCashFlow),
                      ),
                      amountColor: c.netCashFlow > 0
                          ? scheme.primary
                          : c.netCashFlow < 0
                          ? scheme.error
                          : null,
                    );
                  },
                ),
            ],
          ),
          _title(context, 'Net worth history'),
          _card(
            context,
            [
              for (final month in months)
                Builder(
                  builder: (context) {
                    final end = DateTime(month.year, month.month + 1, 0);
                    return AppFinancialListRow(
                      title: DateHelper.formatMonthYear(month),
                      amount: _money(
                        calc
                            .position(through: end.isAfter(now) ? now : end)
                            .netWorth,
                      ),
                    );
                  },
                ),
            ],
          ),
        ],
      );
    }),
  );

  Widget _title(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: AppSectionTitle(title),
  );

  Widget _card(BuildContext context, List<Widget> rows) => Card(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    elevation: 0,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            rows[i],
          ],
        ],
      ),
    ),
  );

  String _money(int cents) => CurrencyHelper.formatAmount(Money.bdt(cents));
}
