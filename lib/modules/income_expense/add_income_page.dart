import 'package:flutter/material.dart';
import '../../core/widgets/app_ui.dart';
import 'package:get/get.dart';
import '../accounts/account_selector.dart';

import '../../core/utils/helpers.dart';
import '../../core/db/app_database.dart';
import '../../core/routes/app_routes.dart';
import '../income_source/income_source_controller.dart';
import 'income_controller.dart';

class AddIncomePage extends StatefulWidget {
  const AddIncomePage({super.key});

  @override
  State<AddIncomePage> createState() => _AddIncomePageState();
}

class _AddIncomePageState extends State<AddIncomePage> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  late final incomeController = Get.find<IncomeController>();
  late final incomeSourceController = Get.find<IncomeSourceController>();

  String? _selectedSourceId;
  late DateTime _selectedDate;
  bool _saving = false;
  bool _isEdit = false;
  String? _editingId;
  String? _accountId;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _selectedSourceId = incomeSourceController.incomeSources.isNotEmpty
        ? incomeSourceController.incomeSources.first.id
        : null;
    final args = Get.arguments;
    if (args != null && args is Income) {
      _isEdit = true;
      _editingId = args.id;
      _accountId = args.accountId;
      _selectedDate = args.incomeDate;
      _selectedSourceId = args.sourceId;
      _amountController.text = args.amount.toString();
      _noteController.text = args.note ?? '';
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_isEdit ? 'Edit Income' : 'Add Income'),
      actions: [
        if (_isEdit && _editingId != null)
          IconButton(
            tooltip: 'Delete income',
            icon: Icon(
              Icons.delete_outline_rounded,
              color: Theme.of(context).colorScheme.error,
            ),
            onPressed: _saving ? null : _confirmDelete,
          ),
      ],
    ),
    body: Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          AppAmountField(controller: _amountController, prominent: true),
          const SizedBox(height: 16),
          Obx(() {
            final items = incomeSourceController.incomeSources;
            final preferredId =
                _selectedSourceId ?? (_isEdit ? null : items.firstOrNull?.id);
            final selected = items.any((x) => x.id == preferredId)
                ? preferredId
                : null;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  key: ValueKey(selected),
                  initialValue: selected,
                  isExpanded: true,
                  disabledHint: const Text('No income sources yet'),
                  decoration: const InputDecoration(labelText: 'Income Source'),
                  items: items
                      .map(
                        (x) => DropdownMenuItem(
                          value: x.id,
                          child: Text(x.name, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: items.isEmpty
                      ? null
                      : (v) => setState(() => _selectedSourceId = v),
                  onSaved: (v) => _selectedSourceId = v,
                  validator: (v) => items.isEmpty
                      ? 'Add an income source first'
                      : v == null
                      ? 'Select an income source'
                      : null,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => Get.toNamed(AppRoutes.incomeSources),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add income source'),
                  ),
                ),
              ],
            );
          }),
          const SizedBox(height: 8),
          AccountSelector(
            transactionDate: _selectedDate,
            value: _accountId,
            label: 'Receive Into',
            onChanged: (v) => setState(() => _accountId = v),
          ),
          const SizedBox(height: 16),
          AppDateField(label: 'Date', date: _selectedDate, onTap: _pickDate),
          const SizedBox(height: 16),
          TextFormField(
            controller: _noteController,
            textCapitalization: TextCapitalization.sentences,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Note (optional)'),
            validator: ValidationHelper.validateNote,
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              onPressed: _saving ? null : _submitForm,
              child: Text(
                _saving
                    ? 'Saving…'
                    : _isEdit
                    ? 'Update Income'
                    : 'Save Income',
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete income?'),
        content: const Text('This income entry will be removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'Delete',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && _editingId != null) {
      await incomeController.deleteIncome(_editingId!);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Future<void> _submitForm() async {
    if (_saving) return;
    final form = _formKey.currentState!;
    if (!form.validate()) return;
    form.save();

    if (_selectedSourceId == null) {
      Get.snackbar('Error', 'Please select an income source');
      return;
    }

    final amount = CurrencyHelper.parseAmount(_amountController.text);

    final sourceName = incomeSourceController
        .getIncomeSourceById(_selectedSourceId!)
        ?.name;

    setState(() => _saving = true);
    try {
      if (_isEdit && _editingId != null) {
        await incomeController.updateIncome(
          id: _editingId!,
          amount: amount,
          accountId: _accountId,
          sourceId: _selectedSourceId,
          source: sourceName,
          note: _noteController.text.trim(),
          date: _selectedDate,
        );
      } else {
        await incomeController.addIncome(
          amount: amount,
          accountId: _accountId,
          sourceId: _selectedSourceId,
          source: sourceName,
          note: _noteController.text.trim(),
          date: _selectedDate,
        );
      }
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
        Get.snackbar(
          'Success',
          _isEdit ? 'Income updated successfully' : 'Income added successfully',
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is ArgumentError
                  ? error.message.toString()
                  : 'Could not save income. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
