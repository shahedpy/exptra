import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/utils/helpers.dart';
import '../../core/widgets/app_ui.dart';
import 'report_controller.dart';
import '../accounts/financial_reports_page.dart';

class ReportPage extends StatelessWidget {
  const ReportPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(ReportController());
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: Obx(() {
        final dataType = controller.selectedDataType.value;
        final reportType = controller.selectedType.value;
        final isMonthly = reportType == ReportType.monthWise;
        final items = controller.activeReport.toList();
        final totalAmount = items.fold<double>(
          0,
          (sum, item) => sum + item.amount,
        );
        final maxAmount = items.fold<double>(
          0,
          (max, item) => item.amount > max ? item.amount : max,
        );

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              sliver: SliverList.list(
                children: [
                  Card(
                    elevation: 0,
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      leading: Icon(
                        Icons.account_balance_wallet_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      title: const Text('Accounts & Finance'),
                      subtitle: const Text('Balances, statements and history'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Get.to(() => const FinancialReportsPage()),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final (value, label) in const [
                        (ReportDataType.income, 'Income'),
                        (ReportDataType.expense, 'Expense'),
                        (ReportDataType.lend, 'Lend'),
                        (ReportDataType.borrow, 'Borrow'),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: dataType == value,
                          showCheckmark: false,
                          onSelected: (_) => controller.changeDataType(value),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final (value, label) in [
                        (ReportType.dailyWise, 'Daily'),
                        (ReportType.monthWise, 'Monthly'),
                        (
                          ReportType.categoryWise,
                          switch (dataType) {
                            ReportDataType.income => 'By source',
                            ReportDataType.expense => 'By category',
                            _ => 'By person',
                          },
                        ),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: reportType == value,
                          showCheckmark: false,
                          onSelected: (_) => controller.changeType(value),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (!isMonthly) _buildMonthSelector(controller),
                  _buildSummaryCard(theme, isMonthly, items),
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: items.isEmpty
                  ? SliverToBoxAdapter(
                      child: AppEmptyState(
                        icon: Icons.bar_chart_rounded,
                        title: 'No transactions',
                        message: isMonthly
                            ? 'Transactions will appear here as you record them.'
                            : 'Choose another month to see more transactions.',
                      ),
                    )
                  : SliverList.builder(
                      itemCount: items.length,
                      itemBuilder: (_, index) => _buildReportRow(
                        theme,
                        controller,
                        items[index],
                        maxAmount,
                        totalAmount,
                      ),
                    ),
            ),
          ],
        );
      }),
    );
  }

  Widget _buildSummaryCard(
    ThemeData theme,
    bool isMonthly,
    List<ReportSummaryItem> items,
  ) {
    final total = items.fold<double>(0, (sum, item) => sum + item.amount);
    final count = items.fold<int>(
      0,
      (sum, item) => sum + item.transactionCount,
    );
    final color = theme.colorScheme.onPrimaryContainer;
    return Card(
      color: theme.colorScheme.primaryContainer,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isMonthly) ...[
              Text(
                'All months',
                style: theme.textTheme.labelLarge?.copyWith(color: color),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _summaryItem(
                    title: 'Total',
                    value: CurrencyHelper.formatAmount(total),
                    color: color,
                    theme: theme,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _summaryItem(
                    title: 'Transactions',
                    value: count.toString(),
                    color: color,
                    theme: theme,
                    alignEnd: true,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryItem({
    required String title,
    required String value,
    required Color color,
    required ThemeData theme,
    bool alignEnd = false,
  }) => Column(
    crossAxisAlignment: alignEnd
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: theme.textTheme.labelMedium?.copyWith(
          color: color.withValues(alpha: 0.85),
        ),
        textAlign: alignEnd ? TextAlign.end : TextAlign.start,
      ),
      const SizedBox(height: 4),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
        child: Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );

  Widget _buildMonthSelector(ReportController controller) => Row(
    children: [
      IconButton(
        tooltip: 'Previous month',
        onPressed: controller.previousMonth,
        icon: const Icon(Icons.chevron_left_rounded),
      ),
      Expanded(
        child: Text(
          DateHelper.formatMonthYear(controller.selectedMonth.value),
          style: const TextStyle(fontWeight: FontWeight.w600),
          textAlign: TextAlign.center,
        ),
      ),
      IconButton(
        tooltip: 'Next month',
        onPressed: controller.canMoveToNextMonth ? controller.nextMonth : null,
        icon: const Icon(Icons.chevron_right_rounded),
      ),
    ],
  );

  Widget _buildReportRow(
    ThemeData theme,
    ReportController controller,
    ReportSummaryItem item,
    double maxAmount,
    double totalAmount,
  ) {
    final progress = maxAmount <= 0
        ? 0.0
        : (item.amount / maxAmount).clamp(0.0, 1.0);
    final share = totalAmount <= 0
        ? 0
        : ((item.amount / totalAmount) * 100).round();
    final color = controller.colorForItem(item, theme);
    return Card(
      color: theme.colorScheme.surfaceContainerLow,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: AppTrailingAmount(
                    CurrencyHelper.formatAmount(item.amount),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              color: color,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(height: 6),
            Text(
              '${item.transactionCount} ${item.transactionCount == 1 ? 'transaction' : 'transactions'} • $share%',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
