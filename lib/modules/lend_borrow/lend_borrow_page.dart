import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/constants/app_constants.dart';
import '../../core/routes/app_routes.dart';
import '../../core/utils/helpers.dart';
import '../../core/db/app_database.dart';
import 'lend_borrow_controller.dart';
import '../accounts/account_selector.dart';
import '../../data/services/financial_calculator.dart';
import '../../core/widgets/app_ui.dart';
import '../accounts/account_controller.dart';

class LendBorrowPage extends StatefulWidget {
  final int initialIndex;
  final bool outstandingOnly;
  const LendBorrowPage({
    super.key,
    this.initialIndex = 0,
    this.outstandingOnly = false,
  });

  @override
  State<LendBorrowPage> createState() => _LendBorrowPageState();
}

class _LendBorrowPageState extends State<LendBorrowPage> {
  late int _selectedIndex; // 0 = All, 1 = Lend, 2 = Borrow
  late bool _outstandingOnly;
  bool _showSearch = false;
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex;
    _outstandingOnly = widget.outstandingOnly;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<LendBorrowController>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lend & Borrow'),
        actions: [
          Obx(() {
            final hasAny =
                controller.lends.isNotEmpty || controller.borrows.isNotEmpty;
            if (!hasAny) return const SizedBox.shrink();
            return IconButton(
              tooltip: _showSearch ? 'Hide search' : 'Search people or notes',
              icon: Icon(
                _showSearch ? Icons.search_off_rounded : Icons.search_rounded,
              ),
              onPressed: () {
                setState(() {
                  _showSearch = !_showSearch;
                  if (!_showSearch) {
                    _searchController.clear();
                    _query = '';
                  }
                });
              },
            );
          }),
        ],
      ),
      body: Column(
        children: [
          Obx(() {
            final receive = controller.lends.fold<int>(
              0,
              (sum, e) =>
                  sum +
                  (controller.outstandingLends[e.id] ?? Money.cents(e.amount)),
            );
            final pay = controller.borrows.fold<int>(
              0,
              (sum, e) =>
                  sum +
                  (controller.outstandingBorrows[e.id] ??
                      Money.cents(e.amount)),
            );
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _BalanceCard(
                          label: 'To Receive',
                          amount: receive,
                          icon: Icons.call_received_rounded,
                          iconColor: scheme.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _BalanceCard(
                          label: 'To Pay',
                          amount: pay,
                          icon: Icons.call_made_rounded,
                          iconColor: scheme.error,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  AppActionRow(
                    firstLabel: 'Add Lend',
                    firstIcon: Icons.add_rounded,
                    onFirst: () => Get.toNamed(AppRoutes.addLend),
                    secondLabel: 'Add Borrow',
                    secondIcon: Icons.add_rounded,
                    onSecond: () => Get.toNamed(AppRoutes.addBorrow),
                  ),
                  if (_showSearch) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _searchController,
                      autofocus: true,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search_rounded),
                        hintText: 'Search person or note',
                        suffixIcon: _query.isNotEmpty
                            ? IconButton(
                                tooltip: 'Clear search',
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                                icon: const Icon(Icons.close_rounded),
                              )
                            : null,
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ],
                ],
              ),
            );
          }),
          // Filter chips
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.defaultPadding,
              12,
              AppConstants.defaultPadding,
              4,
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (index, label) in [
                    (0, 'All'),
                    (1, 'To Receive'),
                    (2, 'To Pay'),
                  ]) ...[
                    ChoiceChip(
                      label: Text(label),
                      selected: _selectedIndex == index,
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _selectedIndex = index),
                    ),
                    const SizedBox(width: 6),
                  ],
                  FilterChip(
                    label: const Text('Outstanding only'),
                    selected: _outstandingOnly,
                    visualDensity: VisualDensity.compact,
                    onSelected: (v) => setState(() => _outstandingOnly = v),
                  ),
                ],
              ),
            ),
          ),

          // Content
          Expanded(
            child: Obx(() {
              final q = _query.trim().toLowerCase();
              final outstandingLends = Map<String, int>.from(
                controller.outstandingLends,
              );
              final outstandingBorrows = Map<String, int>.from(
                controller.outstandingBorrows,
              );
              final lends = controller.lends.where((entry) {
                if (_outstandingOnly &&
                    (outstandingLends[entry.id] ?? Money.cents(entry.amount)) <=
                        0) {
                  return false;
                }
                if (q.isEmpty) return true;
                return entry.personName.toLowerCase().contains(q) ||
                    (entry.note?.toLowerCase().contains(q) ?? false);
              }).toList();
              final borrows = controller.borrows.where((entry) {
                if (_outstandingOnly &&
                    (outstandingBorrows[entry.id] ??
                            Money.cents(entry.amount)) <=
                        0) {
                  return false;
                }
                if (q.isEmpty) return true;
                return entry.personName.toLowerCase().contains(q) ||
                    (entry.note?.toLowerCase().contains(q) ?? false);
              }).toList();

              final items = switch (_selectedIndex) {
                1 => [...lends]..sort((a, b) => b.lendDate.compareTo(a.lendDate)),
                2 => [...borrows]
                  ..sort((a, b) => b.borrowDate.compareTo(a.borrowDate)),
                _ => <dynamic>[...lends, ...borrows]
                  ..sort((a, b) {
                    final aDate = a is Lend
                        ? a.lendDate
                        : (a as Borrow).borrowDate;
                    final bDate = b is Lend
                        ? b.lendDate
                        : (b as Borrow).borrowDate;
                    return bDate.compareTo(aDate);
                  }),
              };

              if (items.isEmpty) {
                final showBorrow = _selectedIndex == 2;
                final hasUnfilteredData =
                    controller.lends.isNotEmpty || controller.borrows.isNotEmpty;
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    AppEmptyState(
                      icon: Icons.sync_alt_rounded,
                      title: _outstandingOnly
                          ? 'No outstanding balances'
                          : q.isNotEmpty
                          ? 'No matching entries'
                          : _selectedIndex == 1
                          ? 'No lend entries yet'
                          : _selectedIndex == 2
                          ? 'No borrow entries yet'
                          : 'No lend or borrow records',
                      message: _outstandingOnly && hasUnfilteredData
                          ? 'All balances in this view have been settled.'
                          : q.isNotEmpty
                          ? 'Try another name or note.'
                          : 'Record money you lend or borrow to track repayments.',
                      actionLabel: _outstandingOnly && hasUnfilteredData
                          ? 'Show all records'
                          : q.isNotEmpty
                          ? null
                          : (showBorrow ? 'Add Borrow' : 'Add Lend'),
                      onAction: _outstandingOnly && hasUnfilteredData
                          ? () => setState(() => _outstandingOnly = false)
                          : q.isNotEmpty
                          ? null
                          : () => Get.toNamed(
                              showBorrow
                                  ? AppRoutes.addBorrow
                                  : AppRoutes.addLend,
                            ),
                    ),
                  ],
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(
                  AppConstants.defaultPadding,
                  6,
                  AppConstants.defaultPadding,
                  24,
                ),
                itemCount: items.length + 1,
                itemBuilder: (_, index) {
                  if (index == items.length) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Tap to edit. Touch and hold to delete.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    );
                  }
                  return _buildEntryTile(
                    controller,
                    items[index],
                    outstandingLends: outstandingLends,
                    outstandingBorrows: outstandingBorrows,
                  );
                },
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildEntryTile(
    LendBorrowController controller,
    dynamic entry, {
    required Map<String, int> outstandingLends,
    required Map<String, int> outstandingBorrows,
  }) {
    final isLend = entry is Lend;
    final String id = entry.id;
    final String personName = entry.personName;
    final double amount = entry.amount;
    final String? note = entry.note;
    final String? accountId = entry.accountId;
    final DateTime date = isLend ? entry.lendDate : entry.borrowDate;
    final totalCents = Money.cents(amount);
    final outstanding = isLend
        ? outstandingLends[id] ?? totalCents
        : outstandingBorrows[id] ?? totalCents;
    final type = isLend
        ? LendBorrowController.typeLend
        : LendBorrowController.typeBorrow;
    final status = outstanding == 0
        ? 'Paid'
        : outstanding < totalCents
        ? 'Partial'
        : 'Outstanding';
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final account = accountId == null
        ? null
        : Get.find<AccountController>().accounts
              .where((a) => a.id == accountId)
              .firstOrNull;
    final accountName = account == null
        ? 'Unassigned account'
        : '${account.institutionName.isEmpty ? '' : '${account.institutionName} '}${account.name}';
    final progress = totalCents > 0
        ? ((totalCents - outstanding) / totalCents).clamp(0.0, 1.0)
        : 0.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        color: scheme.surfaceContainerLow,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Get.toNamed(
            isLend ? AppRoutes.addLend : AppRoutes.addBorrow,
            arguments: entry,
          ),
          onLongPress: () => _confirmDelete(controller, id, type, personName),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: isLend
                      ? scheme.primaryContainer
                      : scheme.errorContainer,
                  child: Icon(
                    isLend
                        ? Icons.call_made_rounded
                        : Icons.call_received_rounded,
                    size: 18,
                    color: isLend
                        ? scheme.onPrimaryContainer
                        : scheme.onErrorContainer,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        personName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${isLend ? 'Lend' : 'Borrow'} • $status',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: outstanding == 0
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                          fontWeight: outstanding == 0 ? FontWeight.w600 : null,
                        ),
                      ),
                      Text(
                        '${isLend ? 'From' : 'Into'} $accountName',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (outstanding < totalCents && outstanding > 0) ...[
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: progress,
                          minHeight: 5,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Original ${CurrencyHelper.formatAmount(amount)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (note?.isNotEmpty == true)
                        Text(
                          note!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      Text(
                        DateHelper.getRelativeDate(date),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      AppTrailingAmount(
                        CurrencyHelper.formatAmount(Money.bdt(outstanding)),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (outstanding > 0)
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: () => _showRepayment(
                            controller,
                            id: id,
                            type: type,
                            outstanding: outstanding,
                            originalDate: date,
                          ),
                          child: Text(isLend ? 'Receive' : 'Repay'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    LendBorrowController controller,
    String id,
    String type,
    String personName,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete entry?'),
        content: Text(
          'The record for $personName and any repayments will be removed '
          'from your balances and reports.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Delete',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) await controller.deleteEntry(id, type);
  }

  Future<void> _showRepayment(
    LendBorrowController controller, {
    required String id,
    required String type,
    required int outstanding,
    required DateTime originalDate,
  }) async {
    String amountText = Money.bdt(outstanding).toStringAsFixed(2);
    String? accountId;
    DateTime date = DateTime.now();
    final formKey = GlobalKey<FormState>();
    final accounts = Get.find<AccountController>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          title: Text(
            type == LendBorrowController.typeLend
                ? 'Receive repayment'
                : 'Repay borrowing',
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Outstanding: ${CurrencyHelper.formatAmount(Money.bdt(outstanding))}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                AccountSelector(
                  value: accountId,
                  label: type == LendBorrowController.typeLend
                      ? 'Receive into account'
                      : 'Pay from account',
                  transactionDate: date,
                  onChanged: (v) => setDialogState(() => accountId = v),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: amountText,
                  onChanged: (value) => amountText = value,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Amount',
                    prefixText: '৳ ',
                  ),
                  validator: (v) {
                    final parsed = double.tryParse(v ?? '');
                    if (parsed == null ||
                        !(parsed * 100).isFinite ||
                        Money.cents(parsed) <= 0 ||
                        Money.cents(parsed) > outstanding) {
                      return 'Enter an amount up to the outstanding balance';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                AppDateField(
                  label: 'Repayment Date',
                  date: date,
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: date,
                      firstDate: originalDate,
                      lastDate: DateTime.now(),
                    );
                    if (picked != null) setDialogState(() => date = picked);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            Obx(
              () => FilledButton(
                onPressed: accounts.activeAccounts.any((a) => a.id == accountId)
                    ? () {
                        if (formKey.currentState!.validate()) {
                          Navigator.pop(dialogContext, true);
                        }
                      }
                    : null,
                child: const Text('Record'),
              ),
            ),
          ],
        ),
      ),
    );
    if (saved == true && accountId != null) {
      try {
        await controller.repay(
          id: id,
          type: type,
          accountId: accountId!,
          amount: double.parse(amountText),
          date: date,
        );
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Repayment recorded')));
        }
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('$error')));
        }
      }
    }
  }
}

class _BalanceCard extends StatelessWidget {
  final String label;
  final int amount;
  final IconData icon;
  final Color iconColor;
  const _BalanceCard({
    required this.label,
    required this.amount,
    required this.icon,
    required this.iconColor,
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.surfaceContainerLow,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: iconColor),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                CurrencyHelper.formatAmount(Money.bdt(amount)),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
