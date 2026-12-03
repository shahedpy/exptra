import 'package:flutter/material.dart';
import '../../core/widgets/app_ui.dart';
import 'package:get/get.dart';
import '../accounts/account_selector.dart';

import '../../core/db/app_database.dart';
import '../../core/utils/helpers.dart';
import 'lend_borrow_controller.dart';

class AddBorrowPage extends StatefulWidget {
  const AddBorrowPage({super.key});

  @override
  State<AddBorrowPage> createState() => _AddBorrowPageState();
}

class _AddBorrowPageState extends State<AddBorrowPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  late final LendBorrowController controller = Get.find<LendBorrowController>();

  late DateTime _selectedDate;
  bool _saving = false;
  bool _isEdit = false;
  String? _editingId;
  String? _accountId;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();

    final args = Get.arguments;
    if (args != null && args is Borrow) {
      _isEdit = true;
      _editingId = args.id;
      _accountId = args.accountId;
      _selectedDate = args.borrowDate;
      _nameController.text = args.personName;
      _amountController.text = args.amount.toString();
      _noteController.text = args.note ?? '';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_isEdit ? 'Edit Borrow' : 'Add Borrow'),
      actions: [
        if (_isEdit && _editingId != null)
          IconButton(
            tooltip: 'Delete borrow',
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
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Borrowing increases your account balance and creates money to pay.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Person',
              hintText: 'Name',
            ),
            validator: (v) => v == null || v.trim().isEmpty
                ? 'Person name is required'
                : null,
          ),
          const SizedBox(height: 16),
          AppAmountField(controller: _amountController, prominent: true),
          const SizedBox(height: 16),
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
                    ? 'Update Borrow'
                    : 'Save Borrow',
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
        title: const Text('Delete entry?'),
        content: Text(
          'The record for ${_nameController.text.trim()} and any repayments will be removed.',
        ),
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
      await controller.deleteEntry(
        _editingId!,
        LendBorrowController.typeBorrow,
      );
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
    if (!_formKey.currentState!.validate()) return;

    final amount = CurrencyHelper.parseAmount(_amountController.text);

    setState(() => _saving = true);
    try {
      if (_isEdit && _editingId != null) {
        await controller.updateEntry(
          id: _editingId!,
          personName: _nameController.text.trim(),
          amount: amount,
          accountId: _accountId,
          type: LendBorrowController.typeBorrow,
          note: _noteController.text.trim(),
          date: _selectedDate,
        );
      } else {
        await controller.addEntry(
          personName: _nameController.text.trim(),
          amount: amount,
          accountId: _accountId,
          type: LendBorrowController.typeBorrow,
          note: _noteController.text.trim(),
          date: _selectedDate,
        );
      }
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
        Get.snackbar(
          'Success',
          _isEdit ? 'Borrow updated successfully' : 'Borrow added successfully',
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is ArgumentError
                  ? error.message.toString()
                  : 'Could not save borrow. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
