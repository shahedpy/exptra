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
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: const Icon(Icons.compare_arrows),
            title: const Text('Balance change between dates'),
            onTap: () => Get.to(() => const ComparisonPage()),
          ),
          ListTile(
            leading: const Icon(Icons.search),
            title: const Text('Search financial history'),
            onTap: () => Get.to(() => const FinancialHistoryPage()),
          ),
          if (accounts.isEmpty)
            const AppEmptyState(
              title: 'No accounts yet',
              message: 'Add an account to see balances and asset allocation.',
            )
          else ...[
            _title(context, 'Account balances'),
            for (final a in accounts)
              AppFinancialListRow(
                title: a.name,
                subtitle: a.institutionName.isEmpty ? null : a.institutionName,
                amount: _money(calc.balanceOf(a)),
                onTap: () => Get.to(() => AccountDetailPage(accountId: a.id)),
              ),
            _title(context, 'Bank balances'),
            for (final entry in institutions.entries)
              AppFinancialListRow(
                title: entry.key,
                amount: _money(entry.value),
              ),
            _title(context, 'Asset allocation'),
            for (final entry in allocation.entries)
              AppFinancialListRow(
                title: entry.key,
                amount: _money(entry.value),
              ),
          ],
          _title(context, 'Money to receive'),
          if (receivables.isEmpty) const Text('No outstanding receivables'),
          for (final l in receivables)
            AppFinancialListRow(
              title: l.personName,
              amount: _money(calc.outstandingLend(l)),
            ),
          _title(context, 'Money to pay'),
          if (payables.isEmpty) const Text('No outstanding payables'),
          for (final b in payables)
            AppFinancialListRow(
              title: b.personName,
              amount: _money(calc.outstandingBorrow(b)),
            ),
          _title(context, 'Monthly income / expense / net cash flow'),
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
                  amount: _money(c.netCashFlow),
                );
              },
            ),
          _title(context, 'Net worth history'),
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
      );
    }),
  );

  Widget _title(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );
  String _money(int cents) => CurrencyHelper.formatAmount(Money.bdt(cents));
}
