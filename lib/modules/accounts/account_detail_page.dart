import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/db/app_database.dart';
import '../../core/utils/helpers.dart';
import '../../core/widgets/app_ui.dart';
import '../../data/services/financial_calculator.dart';
import 'account_controller.dart';
import 'account_form_page.dart';

class AccountDetailPage extends StatefulWidget {
  final String accountId;
  const AccountDetailPage({super.key, required this.accountId});
  @override
  State<AccountDetailPage> createState() => _AccountDetailPageState();
}

class _AccountDetailPageState extends State<AccountDetailPage> {
  String type = 'all', query = '';
  DateTimeRange? range;
  final controller = Get.find<AccountController>();

  @override
  void initState() {
    super.initState();
    controller.loadSnapshots(widget.accountId);
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final calc = controller.calculator.value;
    if (calc == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final account = controller.accounts.firstWhere(
      (a) => a.id == widget.accountId,
    );
    final allEntries = calc.statementEntries(account);
    final running = <String, int>{};
    var balance = Money.cents(account.openingBalance);
    for (final e in allEntries) {
      balance += e.amount;
      running['${e.type}:${e.id}'] = balance;
    }
    final entries = allEntries
        .where(
          (e) =>
              (type == 'all' || e.type == type) &&
              (range == null ||
                  (!e.date.isBefore(range!.start) &&
                      !e.date.isAfter(
                        DateTime(
                          range!.end.year,
                          range!.end.month,
                          range!.end.day,
                          23,
                          59,
                          59,
                        ),
                      ))) &&
              (query.isEmpty ||
                  '${e.title} ${e.note ?? ''} ${e.person ?? ''} ${Money.bdt(e.amount)}'
                      .toLowerCase()
                      .contains(query.toLowerCase())),
        )
        .toList()
        .reversed
        .toList();
    final snapshots = controller.snapshots
        .where((s) => s.accountId == account.id)
        .toList();
    final latest = snapshots.isEmpty ? null : snapshots.first;
    bool resolved(AccountBalanceSnapshot snapshot) => calc.adjustments.any(
      (a) => !a.isDeleted && a.snapshotId == snapshot.id,
    );
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Account Statement'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit account',
            onPressed: () => Get.to(() => AccountFormPage(account: account)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Card(
            color: scheme.primaryContainer,
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    account.name,
                    style: textTheme.titleLarge?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    [
                      if (account.institutionName.isNotEmpty)
                        account.institutionName,
                      calc.typeNameOf(account),
                      account.currency,
                    ].join(' • '),
                    style: textTheme.bodyMedium?.copyWith(
                      color: scheme.onPrimaryContainer.withValues(alpha: 0.85),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Calculated balance',
                    style: textTheme.labelLarge?.copyWith(
                      color: scheme.onPrimaryContainer.withValues(alpha: 0.85),
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      CurrencyHelper.formatAmount(
                        Money.bdt(calc.balanceOf(account)),
                      ),
                      style: textTheme.headlineMedium?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (latest != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Last checked ${DateHelper.formatDate(latest.date)} • Difference ${CurrencyHelper.formatAmount(latest.difference)}',
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                  if (latest != null &&
                      Money.cents(latest.difference) != 0 &&
                      !resolved(latest)) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Reconciliation difference recorded',
                      style: textTheme.labelMedium?.copyWith(
                        color: scheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => _record(account, calc.balanceOf(account)),
                icon: const Icon(Icons.fact_check_outlined, size: 18),
                label: const Text('Record actual balance'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(1900),
                    lastDate: DateTime.now(),
                    initialDateRange: range,
                  );
                  if (mounted && picked != null) setState(() => range = picked);
                },
                icon: const Icon(Icons.date_range_outlined, size: 18),
                label: const Text('Dates'),
              ),
              if (range != null)
                InputChip(
                  label: Text(
                    '${DateHelper.formatDate(range!.start)} – ${DateHelper.formatDate(range!.end)}',
                  ),
                  deleteButtonTooltipMessage: 'Clear date range',
                  onDeleted: () => setState(() => range = null),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: 'Search note, person, amount',
              suffixIcon: query.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      onPressed: () => setState(() => query = ''),
                      icon: const Icon(Icons.close_rounded),
                    )
                  : null,
            ),
            onChanged: (v) => setState(() => query = v),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in const [
                'all',
                'income',
                'expense',
                'transfer',
                'lend',
                'borrow',
                'adjustment',
              ])
                ChoiceChip(
                  label: Text(t[0].toUpperCase() + t.substring(1)),
                  selected: type == t,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => type = t),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            const AppEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No matching transactions',
              message: 'Try clearing filters or selecting another date range.',
            )
          else
            Card(
              color: scheme.surfaceContainerLow,
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Column(
                  children: [
                    for (var i = 0; i < entries.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      AppFinancialListRow(
                        icon: _icon(entries[i].type),
                        title: entries[i].title,
                        subtitle:
                            '${DateHelper.formatDate(entries[i].date)}${entries[i].note == null || entries[i].note!.isEmpty ? '' : ' • ${entries[i].note}'}\nRunning: ${CurrencyHelper.formatAmount(Money.bdt(running['${entries[i].type}:${entries[i].id}'] ?? 0))}',
                        amount:
                            '${entries[i].amount >= 0 ? '+' : ''}${CurrencyHelper.formatAmount(Money.bdt(entries[i].amount))}',
                        amountColor: entries[i].amount > 0
                            ? scheme.primary
                            : entries[i].amount < 0
                            ? scheme.error
                            : null,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),
          const AppSectionTitle('Balance checks'),
          const SizedBox(height: 8),
          if (snapshots.isEmpty)
            const AppEmptyState(
              icon: Icons.fact_check_outlined,
              title: 'No balance checks yet',
              message:
                  'Record your actual bank or wallet balance to verify against your transactions.',
            ),
          for (final s in snapshots)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                color: scheme.surfaceContainerLow,
                elevation: 0,
                child: ListTile(
                  title: Text(
                    '${DateHelper.formatDate(s.date)} • Actual ${CurrencyHelper.formatAmount(s.actualBalance)}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    'Calculated ${CurrencyHelper.formatAmount(s.calculatedBalance)} • Difference ${CurrencyHelper.formatAmount(s.difference)}',
                  ),
                  trailing: Money.cents(s.difference) == 0 || resolved(s)
                      ? resolved(s)
                            ? Chip(
                                label: const Text('Adjusted'),
                                visualDensity: VisualDensity.compact,
                              )
                            : null
                      : FilledButton.tonal(
                          onPressed: () => _adjust(s),
                          child: const Text('Adjust'),
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  });

  IconData _icon(String type) => switch (type) {
    'income' => Icons.add_circle_outline,
    'expense' => Icons.remove_circle_outline,
    'transfer' => Icons.swap_horiz,
    'lend' => Icons.call_made,
    'borrow' => Icons.call_received,
    _ => Icons.tune,
  };

  Future<void> _record(Account account, int currentCalculatedCents) async {
    final formKey = GlobalKey<FormState>();
    final amount = TextEditingController();
    final note = TextEditingController();
    var date = DateTime.now();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Text('Actual balance'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Calculated balance: ${CurrencyHelper.formatAmount(Money.bdt(currentCalculatedCents))}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: amount,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Actual balance',
                    hintText: '0.00',
                    prefixText: '৳ ',
                  ),
                  validator: (value) {
                    final normalized = (value ?? '')
                        .replaceAll(',', '')
                        .trim();
                    final parsed = double.tryParse(normalized);
                    if (parsed == null || !parsed.isFinite) {
                      return 'Enter a valid balance';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                AppDateField(
                  label: 'Check Date',
                  date: date,
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: date,
                      firstDate: account.openingBalanceDate,
                      lastDate: DateTime.now(),
                    );
                    if (picked != null) setDialogState(() => date = picked);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: note,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: const Text('Record'),
            ),
          ],
        ),
      ),
    );
    if (result == true) {
      final parsedAmount = CurrencyHelper.parseAmount(amount.text);
      try {
        final snapshot = await controller.repository.recordSnapshot(
          accountId: account.id,
          date: date,
          actual: parsedAmount,
          note: note.text.trim(),
        );
        await controller.loadSnapshots(account.id);
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Balance check saved'),
            content: Text(
              'Calculated: ${CurrencyHelper.formatAmount(snapshot.calculatedBalance)}\n'
              'Actual: ${CurrencyHelper.formatAmount(snapshot.actualBalance)}\n'
              'Difference: ${CurrencyHelper.formatAmount(snapshot.difference)}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
              if (Money.cents(snapshot.difference) != 0)
                FilledButton(
                  onPressed: () async {
                    Navigator.pop(context);
                    await _adjust(snapshot);
                  },
                  child: const Text('Create Balance Adjustment'),
                ),
            ],
          ),
        );
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('$error')));
        }
      }
    }
    amount.dispose();
    note.dispose();
  }

  Future<void> _adjust(AccountBalanceSnapshot snapshot) async {
    try {
      await controller.repository.adjustSnapshot(snapshot);
      await controller.reload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Balance adjustment created')),
        );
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
