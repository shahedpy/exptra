import 'package:flutter/material.dart';

import '../account_type/account_type_page.dart';
import '../bank/bank_page.dart';
import '../expense_category/expense_category_page.dart';
import '../income_source/income_source_page.dart';

enum ManageListsTab {
  expenseCategories('Expense Categories'),
  incomeSources('Income Sources'),
  banks('Banks'),
  accountTypes('Account Types');

  const ManageListsTab(this.label);

  final String label;
}

class ManageListsPage extends StatefulWidget {
  const ManageListsPage({
    super.key,
    this.initialTab = ManageListsTab.expenseCategories,
    this.selectCreatedAccountType = false,
  });

  final ManageListsTab initialTab;
  final bool selectCreatedAccountType;

  @override
  State<ManageListsPage> createState() => _ManageListsPageState();
}

class _ManageListsPageState extends State<ManageListsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late int _lastTab;

  @override
  void initState() {
    super.initState();
    _lastTab = widget.initialTab.index;
    _tabs = TabController(
      length: ManageListsTab.values.length,
      initialIndex: _lastTab,
      vsync: this,
    )..addListener(_unfocusPreviousTab);
  }

  void _unfocusPreviousTab() {
    if (_tabs.index == _lastTab) return;
    _lastTab = _tabs.index;
    FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Manage lists'),
      bottom: TabBar(
        controller: _tabs,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        labelPadding: const EdgeInsets.symmetric(horizontal: 12),
        tabs: [for (final tab in ManageListsTab.values) Tab(text: tab.label)],
      ),
    ),
    body: SafeArea(
      top: false,
      bottom: false,
      child: TabBarView(
        controller: _tabs,
        children: [
          const ExpenseCategoryPage(),
          const IncomeSourcePage(),
          const BankPage(),
          AccountTypePage(
            onCreated: widget.selectCreatedAccountType
                ? (id) => Navigator.pop(context, id)
                : null,
          ),
        ],
      ),
    ),
  );
}
