import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/db/app_database.dart';
import '../../core/utils/helpers.dart';
import '../../core/widgets/app_ui.dart';
import '../../data/services/financial_calculator.dart';
import 'account_controller.dart';
import 'account_form_page.dart';

enum _AccountPickerAction { addAccount }

class AccountSelector extends StatelessWidget {
  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;
  final DateTime transactionDate;
  final String? excludeId;
  final String? helperText;
  const AccountSelector({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    required this.transactionDate,
    this.excludeId,
    this.helperText,
  });

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<AccountController>();
    return Obx(() {
      final activeAccounts = controller.activeAccounts;
      final accounts = activeAccounts.where((a) => a.id != excludeId).toList();
      final selected = accounts.where((a) => a.id == value).firstOrNull;
      final canSelect = accounts.isNotEmpty;
      return FormField<String>(
        key: ValueKey('$label-$value-$excludeId'),
        initialValue: selected?.id,
        validator: (_) =>
            canSelect && selected == null ? 'Select an account' : null,
        builder: (field) => InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            FocusManager.instance.primaryFocus?.unfocus();
            final choice = canSelect
                ? await _pick(field.context, controller, accounts)
                : _AccountPickerAction.addAccount;
            if (!field.mounted) return;

            final id = switch (choice) {
              String accountId => accountId,
              _AccountPickerAction.addAccount =>
                await Navigator.of(field.context).push<String>(
                  MaterialPageRoute<String>(
                    builder: (_) =>
                        AccountFormPage(transactionDate: transactionDate),
                  ),
                ),
              _ => null,
            };
            if (id == null || !field.mounted) return;
            field.didChange(id);
            onChanged(id);
          },
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              errorText: field.errorText,
              helperText: !canSelect
                  ? activeAccounts.isEmpty
                        ? 'No active accounts yet'
                        : 'No other active accounts available'
                  : selected == null
                  ? helperText ?? 'Choose an account'
                  : null,
              helperMaxLines: 2,
              suffixIcon: Icon(
                canSelect ? Icons.arrow_drop_down_rounded : Icons.add_rounded,
              ),
            ),
            child: Text(
              selected == null
                  ? canSelect
                        ? 'Select account'
                        : 'Add Account'
                  : '${selected.institutionName.isEmpty ? '' : '${selected.institutionName} • '}${selected.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      );
    });
  }

  Future<Object?> _pick(
    BuildContext context,
    AccountController controller,
    List<Account> accounts,
  ) {
    return showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => _AccountPickerSheet(
        controller: controller,
        accounts: accounts,
        selectedId: value,
        onSelect: (id) => Navigator.pop(sheetContext, id),
        onAddAccount: () =>
            Navigator.pop(sheetContext, _AccountPickerAction.addAccount),
      ),
    );
  }
}

class _AccountPickerSheet extends StatefulWidget {
  final AccountController controller;
  final List<Account> accounts;
  final String? selectedId;
  final ValueChanged<String> onSelect;
  final VoidCallback onAddAccount;

  const _AccountPickerSheet({
    required this.controller,
    required this.accounts,
    required this.selectedId,
    required this.onSelect,
    required this.onAddAccount,
  });

  @override
  State<_AccountPickerSheet> createState() => _AccountPickerSheetState();
}

class _AccountPickerSheetState extends State<_AccountPickerSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final calculator = widget.controller.calculator.value;
    final visible = widget.accounts.where((account) {
      final type = calculator?.typeNameOf(account) ?? account.type;
      return '${account.institutionName} ${account.name} $type'
          .toLowerCase()
          .contains(_query);
    }).toList();
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: SafeArea(
        top: false,
        child: FractionallySizedBox(
          heightFactor: keyboardInset > 0 ? 1 : .65,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Select Account',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: 'Search accounts',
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
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: visible.isEmpty
                      ? ListView(
                          children: const [
                            AppEmptyState(
                              icon: Icons.search_off_rounded,
                              title: 'No matching accounts',
                              message: 'Try another name or account type.',
                            ),
                          ],
                        )
                      : ListView.builder(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          itemCount: visible.length,
                          itemBuilder: (_, i) {
                            final account = visible[i];
                            final type =
                                calculator?.typeNameOf(account) ?? account.type;
                            final isSelected = account.id == widget.selectedId;
                            return AppFinancialListRow(
                              icon: isSelected
                                  ? Icons.check_circle_rounded
                                  : Icons.account_balance_wallet_outlined,
                              title: account.name,
                              subtitle: account.institutionName.isEmpty
                                  ? type
                                  : '${account.institutionName} • $type',
                              amount: calculator == null
                                  ? ''
                                  : CurrencyHelper.formatAmount(
                                      Money.bdt(calculator.balanceOf(account)),
                                    ),
                              onTap: () => widget.onSelect(account.id),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  onPressed: widget.onAddAccount,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add Account'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
