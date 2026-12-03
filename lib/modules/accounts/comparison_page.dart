import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/utils/helpers.dart';
import '../../core/widgets/app_ui.dart';
import '../../data/services/financial_calculator.dart';
import 'account_controller.dart';

class ComparisonPage extends StatefulWidget {
  const ComparisonPage({super.key});
  @override
  State<ComparisonPage> createState() => _ComparisonPageState();
}

class _ComparisonPageState extends State<ComparisonPage> {
  DateTime from = DateTime.now().subtract(const Duration(days: 30));
  DateTime to = DateTime.now();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Balance Comparison')),
    body: Obx(() {
      final calc = Get.find<AccountController>().calculator.value;
      if (calc == null) return const Center(child: CircularProgressIndicator());
      final c = calc.compare(from, to);
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: AppDateField(
                  label: 'From',
                  date: from,
                  onTap: () => _pick(true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppDateField(
                  label: 'To',
                  date: to,
                  onTap: () => _pick(false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            color: scheme.primaryContainer,
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  _row(
                    'Opening net worth',
                    c.opening.netWorth,
                    color: scheme.onPrimaryContainer,
                  ),
                  _row(
                    'Closing net worth',
                    c.closing.netWorth,
                    color: scheme.onPrimaryContainer,
                  ),
                  Divider(
                    color: scheme.onPrimaryContainer.withValues(alpha: 0.2),
                    indent: 16,
                    endIndent: 16,
                  ),
                  _row(
                    'Change',
                    c.change,
                    bold: true,
                    signed: true,
                    color: scheme.onPrimaryContainer,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          const AppSectionTitle('What changed'),
          const SizedBox(height: 8),
          Card(
            color: scheme.surfaceContainerLow,
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  _row('Income', c.income, signed: true),
                  _row('Expense', -c.expense, signed: true),
                  _row('Net cash flow', c.netCashFlow, bold: true, signed: true),
                  const Divider(indent: 16, endIndent: 16),
                  _row('Money lent (asset conversion)', c.moneyLent),
                  _row('Lend repayments', c.lendRepayments),
                  _row('Borrowed (offset by liability)', c.borrowed),
                  _row('Borrow repayments', c.borrowRepayments),
                  _row('Transfers (between accounts)', c.transfers),
                  _row('Adjustments', c.adjustments, signed: true),
                  const Divider(indent: 16, endIndent: 16),
                  _row(
                    'Unexplained / unassigned difference',
                    c.unexplained,
                    bold: true,
                    signed: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: scheme.surfaceContainerLow,
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Transfers, lending, and borrowing do not by themselves change net worth. '
                      'Legacy unassigned records and excluded accounts can create a difference.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }),
  );

  Widget _row(
    String label,
    int cents, {
    bool bold = false,
    bool signed = false,
    Color? color,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : null,
              color: color,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: AppTrailingAmount(
            signed
                ? CurrencyHelper.formatSignedAmount(Money.bdt(cents))
                : CurrencyHelper.formatAmount(Money.bdt(cents)),
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : null,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );

  Future<void> _pick(bool first) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: first ? from : to,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        if (first) {
          from = picked;
          if (to.isBefore(from)) to = from;
        } else {
          to = picked;
          if (from.isAfter(to)) from = to;
        }
      });
    }
  }
}
