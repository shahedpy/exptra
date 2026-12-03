import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/db/app_database.dart';
import '../../core/utils/helpers.dart';
import '../../core/widgets/app_ui.dart';
import '../../data/services/financial_calculator.dart';
import 'account_controller.dart';
import 'account_detail_page.dart';

class FinancialHistoryPage extends StatefulWidget {
  const FinancialHistoryPage({super.key});
  @override
  State<FinancialHistoryPage> createState() => _FinancialHistoryPageState();
}

class _FinancialHistoryPageState extends State<FinancialHistoryPage> {
  String? accountId, institution, type, categoryId, sourceId, person;
  String query = '';
  DateTimeRange? range;
  final searchController = TextEditingController();
  final min = TextEditingController(), max = TextEditingController();
  List<ExpenseCategory> categories = [];
  List<IncomeSource> sources = [];

  bool get _hasActiveFilters =>
      accountId != null ||
      institution != null ||
      type != null ||
      categoryId != null ||
      sourceId != null ||
      person != null ||
      min.text.isNotEmpty ||
      max.text.isNotEmpty ||
      range != null ||
      query.isNotEmpty;

  void _clearAllFilters() {
    searchController.clear();
    min.clear();
    max.clear();
    setState(() {
      accountId = null;
      institution = null;
      type = null;
      categoryId = null;
      sourceId = null;
      person = null;
      range = null;
      query = '';
    });
  }

  @override
  void initState() {
    super.initState();
    final db = Get.find<AppDatabase>();
    Future.wait([
      db.select(db.expenseCategories).get(),
      db.select(db.incomeSources).get(),
    ]).then((rows) {
      if (mounted) {
        setState(() {
          categories = rows[0] as List<ExpenseCategory>;
          sources = rows[1] as List<IncomeSource>;
        });
      }
    });
  }

  @override
  void dispose() {
    searchController.dispose();
    min.dispose();
    max.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Financial History')),
    body: Obx(() {
      final calc = Get.find<AccountController>().calculator.value;
      if (calc == null) return const Center(child: CircularProgressIndicator());
      final accounts = calc.accounts.where((a) => !a.isDeleted).toList();
      final institutions =
          accounts
              .map((a) => a.institutionName)
              .where((s) => s.isNotEmpty)
              .toSet()
              .toList()
            ..sort();
      final people = <String>{
        ...calc.lends.map((e) => e.personName),
        ...calc.borrows.map((e) => e.personName),
      }.toList()..sort();
      final rows = <LedgerEntry>[];
      for (final a in accounts) {
        rows.addAll(calc.entriesFor(a.id));
      }
      final lower = double.tryParse(min.text);
      final upper = double.tryParse(max.text);
      final filtered = rows.where((e) {
        final a = accounts.where((a) => a.id == e.accountId).firstOrNull;
        final absAmount = Money.bdt(e.amount.abs());
        return (accountId == null || e.accountId == accountId) &&
            (institution == null || a?.institutionName == institution) &&
            (type == null || e.type == type) &&
            (categoryId == null || e.categoryId == categoryId) &&
            (sourceId == null || e.sourceId == sourceId) &&
            (person == null || e.person == person) &&
            (lower == null || absAmount >= lower) &&
            (upper == null || absAmount <= upper) &&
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
                '${e.title} ${e.note ?? ''} ${e.person ?? ''}'
                    .toLowerCase()
                    .contains(query.toLowerCase()));
      }).toList()..sort((a, b) => b.date.compareTo(a.date));
      final scheme = Theme.of(context).colorScheme;
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          TextField(
            controller: searchController,
            decoration: InputDecoration(
              labelText: 'Search note or text',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: query.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        searchController.clear();
                        setState(() => query = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    )
                  : null,
            ),
            onChanged: (v) => setState(() => query = v),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 12.0;
              final minWidth = MediaQuery.textScalerOf(context).scale(136);
              final width = constraints.maxWidth >= 2 * minWidth + gap
                  ? (constraints.maxWidth - gap) / 2
                  : constraints.maxWidth;
              final filters = [
                _dropdown(
                  'Account',
                  accountId,
                  accounts
                      .map(
                        (a) => (a.id, '${a.institutionName} ${a.name}'.trim()),
                      )
                      .toList(),
                  (v) => setState(() => accountId = v),
                ),
                _dropdown(
                  'Bank',
                  institution,
                  institutions.map((s) => (s, s)).toList(),
                  (v) => setState(() => institution = v),
                ),
                _dropdown('Type', type, const [
                  ('income', 'Income'),
                  ('expense', 'Expense'),
                  ('transfer', 'Transfer'),
                  ('lend', 'Lend'),
                  ('borrow', 'Borrow'),
                  ('adjustment', 'Adjustment'),
                ], (v) => setState(() => type = v)),
                _dropdown(
                  'Category',
                  categoryId,
                  categories
                      .where((c) => !c.isDeleted)
                      .map((c) => (c.id, c.name))
                      .toList(),
                  (v) => setState(() => categoryId = v),
                ),
                _dropdown(
                  'Source',
                  sourceId,
                  sources
                      .where((s) => !s.isDeleted)
                      .map((s) => (s.id, s.name))
                      .toList(),
                  (v) => setState(() => sourceId = v),
                ),
                _dropdown(
                  'Person',
                  person,
                  people.map((s) => (s, s)).toList(),
                  (v) => setState(() => person = v),
                ),
                _amountFilter('Min amount', min),
                _amountFilter('Max amount', max),
              ];
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final filter in filters)
                    SizedBox(width: width, child: filter),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _selectDateRange,
                  icon: const Icon(Icons.date_range_outlined),
                  label: Text(
                    range == null
                        ? 'Date range'
                        : '${DateHelper.formatDate(range!.start)} – ${DateHelper.formatDate(range!.end)}',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              if (range != null)
                IconButton(
                  tooltip: 'Clear date range',
                  onPressed: () => setState(() => range = null),
                  icon: const Icon(Icons.close_rounded),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (filtered.isNotEmpty)
                Expanded(
                  child: Text(
                    '${filtered.length} ${filtered.length == 1 ? 'transaction' : 'transactions'}',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                )
              else
                const Spacer(),
              if (_hasActiveFilters)
                TextButton.icon(
                  onPressed: _clearAllFilters,
                  icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                  label: const Text('Clear filters'),
                ),
            ],
          ),
          if (filtered.isEmpty)
            const AppEmptyState(
              icon: Icons.search_off_rounded,
              title: 'No matching transactions',
              message: 'Try a different search or change the filters.',
            )
          else
            Card(
              color: scheme.surfaceContainerLow,
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Column(
                  children: [
                    for (var i = 0; i < filtered.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      AppFinancialListRow(
                        title: filtered[i].title,
                        subtitle:
                            '${DateHelper.formatDate(filtered[i].date)} • ${accounts.where((a) => a.id == filtered[i].accountId).firstOrNull?.name ?? 'Account'} • ${filtered[i].type}',
                        amount:
                            '${filtered[i].amount >= 0 ? '+' : ''}${CurrencyHelper.formatAmount(Money.bdt(filtered[i].amount))}',
                        amountColor: filtered[i].amount > 0
                            ? scheme.primary
                            : filtered[i].amount < 0
                            ? scheme.error
                            : null,
                        onTap: () => Get.to(
                          () => AccountDetailPage(
                            accountId: filtered[i].accountId,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
    }),
  );

  Future<void> _selectDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      initialDateRange: range,
    );
    if (mounted && picked != null) setState(() => range = picked);
  }

  Widget _amountFilter(String label, TextEditingController controller) =>
      TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label),
        onChanged: (_) => setState(() {}),
      );

  Widget _dropdown(
    String label,
    String? value,
    List<(String, String)> values,
    ValueChanged<String?> onChanged,
  ) => DropdownButtonFormField<String>(
    key: ValueKey('$label-$value'),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      DropdownMenuItem<String>(
        child: Text(
          'Any ${label.toLowerCase()}',
          overflow: TextOverflow.ellipsis,
        ),
      ),
      for (final (id, text) in values)
        DropdownMenuItem(
          value: id,
          child: Text(text, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: onChanged,
  );
}
