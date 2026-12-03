import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/db/app_database.dart';
import '../../core/routes/app_routes.dart';
import '../../core/utils/helpers.dart';
import '../../core/widgets/app_ui.dart';
import '../../data/services/financial_calculator.dart';
import '../accounts/account_controller.dart';
import '../accounts/account_detail_page.dart';
import '../expense_category/expense_category_controller.dart';
import '../income_source/income_source_controller.dart';
import '../lend_borrow/lend_borrow_controller.dart';
import 'dashboard_controller.dart';

class RecentActivity extends StatelessWidget {
  final DashboardController controller;
  final bool hasEntries;
  const RecentActivity({
    super.key,
    required this.controller,
    required this.hasEntries,
  });

  @override
  Widget build(BuildContext context) => Obx(() {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context).textTheme;
    final entries = controller.entries();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AppSectionTitle('Recent Activity'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (tab, label) in const [
              (DashboardTransactionTab.all, 'All'),
              (DashboardTransactionTab.income, 'Income'),
              (DashboardTransactionTab.expense, 'Expense'),
              (DashboardTransactionTab.transfer, 'Transfer'),
              (DashboardTransactionTab.lendBorrow, 'Lend/Borrow'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: controller.selectedTransactionTab.value == tab,
                showCheckmark: false,
                onSelected: (_) => controller.selectTab(tab),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        if (controller.monthOnly.value)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: InputChip(
              avatar: const Icon(Icons.calendar_month_rounded, size: 16),
              label: const Text('This month'),
              deleteButtonTooltipMessage: 'Show all dates',
              onDeleted: () => controller.monthOnly.value = false,
              visualDensity: VisualDensity.compact,
            ),
          ),
        const SizedBox(height: 8),
        if (entries.isEmpty)
          Card(
            color: scheme.surfaceContainerLow,
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasEntries
                        ? 'No activity in this view'
                        : 'No transactions yet',
                    style: theme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hasEntries
                        ? 'Try another filter or month.'
                        : 'Add your first income or expense to start tracking your finances.',
                    style: theme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (!hasEntries) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: () => Get.toNamed(AppRoutes.addIncome),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Add Income'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => Get.toNamed(AppRoutes.addExpense),
                          icon: const Icon(Icons.remove_rounded, size: 18),
                          label: const Text('Add Expense'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          )
        else
          for (final entry in entries.take(6))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ActivityTile(entry: entry),
            ),
      ],
    );
  });
}

class _ActivityTile extends StatelessWidget {
  final DashboardEntry entry;
  const _ActivityTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final calc = Get.find<AccountController>().calculator.value;
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context).textTheme;
    String title;
    String type;
    String? note;
    String? accountId;
    String? status;
    int amount;
    IconData icon;
    Color avatarBg;
    Color avatarFg;
    Color? amountColor;
    VoidCallback? onTap;
    switch (entry.type) {
      case DashboardEntryType.income:
        final item = entry.record as Income;
        title =
            Get.find<IncomeSourceController>()
                .getIncomeSourceById(item.sourceId ?? '')
                ?.name ??
            item.source ??
            'Income';
        type = 'Income';
        note = item.note;
        accountId = item.accountId;
        amount = Money.cents(item.amount);
        icon = Icons.add_rounded;
        avatarBg = scheme.primaryContainer;
        avatarFg = scheme.onPrimaryContainer;
        amountColor = scheme.primary;
        onTap = () => Get.toNamed(AppRoutes.addIncome, arguments: item);
      case DashboardEntryType.expense:
        final item = entry.record as Expense;
        title =
            Get.find<ExpenseCategoryController>()
                .getCategoryById(item.categoryId)
                ?.name ??
            'Expense';
        type = 'Expense';
        note = item.note;
        accountId = item.accountId;
        amount = -Money.cents(item.amount);
        icon = Icons.remove_rounded;
        avatarBg = scheme.errorContainer;
        avatarFg = scheme.onErrorContainer;
        amountColor = scheme.error;
        onTap = () => Get.toNamed(AppRoutes.addExpense, arguments: item);
      case DashboardEntryType.transfer:
        final item = entry.record as AccountTransfer;
        final fromAccount = calc?.accounts
            .where((a) => a.id == item.fromAccountId)
            .firstOrNull;
        final toAccount = calc?.accounts
            .where((a) => a.id == item.toAccountId)
            .firstOrNull;
        final from = fromAccount?.name ?? 'Account';
        final to = toAccount?.name ?? 'Account';
        title = '$from → $to';
        type = 'Transfer';
        note = item.note;
        accountId = null;
        amount = Money.cents(item.amount);
        icon = Icons.swap_horiz_rounded;
        avatarBg = scheme.secondaryContainer;
        avatarFg = scheme.onSecondaryContainer;
        amountColor = null;
        onTap = () => _showTransferDetails(
          context,
          item: item,
          fromName: from,
          toName: to,
          fromId: fromAccount?.id,
          toId: toAccount?.id,
        );
      case DashboardEntryType.lend:
        final item = entry.record as Lend;
        title = item.personName;
        type = 'Lend';
        note = item.note;
        accountId = item.accountId;
        amount = -Money.cents(item.amount);
        icon = Icons.call_made_rounded;
        avatarBg = scheme.tertiaryContainer;
        avatarFg = scheme.onTertiaryContainer;
        amountColor = null;
        final remaining =
            calc?.outstandingLend(item) ??
            Get.find<LendBorrowController>().outstandingLends[item.id] ??
            amount.abs();
        status = remaining == 0
            ? 'Paid'
            : remaining < amount.abs()
            ? 'Partially paid'
            : 'Outstanding';
        onTap = () => Get.toNamed(AppRoutes.addLend, arguments: item);
      case DashboardEntryType.borrow:
        final item = entry.record as Borrow;
        title = item.personName;
        type = 'Borrow';
        note = item.note;
        accountId = item.accountId;
        amount = Money.cents(item.amount);
        icon = Icons.call_received_rounded;
        avatarBg = scheme.tertiaryContainer;
        avatarFg = scheme.onTertiaryContainer;
        amountColor = null;
        final remaining =
            calc?.outstandingBorrow(item) ??
            Get.find<LendBorrowController>().outstandingBorrows[item.id] ??
            amount;
        status = remaining == 0
            ? 'Returned'
            : remaining < amount
            ? 'Partially returned'
            : 'Outstanding';
        onTap = () => Get.toNamed(AppRoutes.addBorrow, arguments: item);
    }
    final accountName = accountId == null
        ? null
        : calc?.accounts.where((a) => a.id == accountId).firstOrNull?.name;
    final amountText = entry.type == DashboardEntryType.transfer
        ? CurrencyHelper.formatAmount(Money.bdt(amount))
        : CurrencyHelper.formatSignedAmount(Money.bdt(amount));
    return Card(
      color: scheme.surfaceContainerLow,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: avatarBg,
                child: Icon(icon, size: 18, color: avatarFg),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      [type, ?accountName].join(' • '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      DateHelper.getRelativeDate(entry.date),
                      style: theme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (note != null && note.trim().isNotEmpty)
                      Text(
                        note,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    AppTrailingAmount(
                      amountText,
                      style: theme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: amountColor,
                      ),
                    ),
                    if (status != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          status,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.end,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showTransferDetails(
    BuildContext context, {
    required AccountTransfer item,
    required String fromName,
    required String toName,
    String? fromId,
    String? toId,
  }) {
    final theme = Theme.of(context);
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Transfer Details',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                CurrencyHelper.formatAmount(item.amount),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.call_made_rounded),
                title: const Text('From'),
                subtitle: Text(fromName),
                trailing: fromId == null
                    ? null
                    : const Icon(Icons.chevron_right_rounded),
                onTap: fromId == null
                    ? null
                    : () {
                        Navigator.pop(sheetContext);
                        Get.to(() => AccountDetailPage(accountId: fromId));
                      },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.call_received_rounded),
                title: const Text('To'),
                subtitle: Text(toName),
                trailing: toId == null
                    ? null
                    : const Icon(Icons.chevron_right_rounded),
                onTap: toId == null
                    ? null
                    : () {
                        Navigator.pop(sheetContext);
                        Get.to(() => AccountDetailPage(accountId: toId));
                      },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_today_outlined),
                title: const Text('Date'),
                subtitle: Text(DateHelper.formatDate(item.transferDate)),
              ),
              if (item.fee > 0)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: const Text('Transfer Fee'),
                  subtitle: Text(CurrencyHelper.formatAmount(item.fee)),
                ),
              if (item.note != null && item.note!.trim().isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.notes_rounded),
                  title: const Text('Note'),
                  subtitle: Text(item.note!),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
