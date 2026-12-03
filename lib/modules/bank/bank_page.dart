import 'package:flutter/material.dart';
import '../../core/widgets/master_data_list.dart';
import 'package:get/get.dart';

import '../../core/db/app_database.dart';
import 'bank_controller.dart';

class BankPage extends StatefulWidget {
  const BankPage({super.key});

  @override
  State<BankPage> createState() => _BankPageState();
}

class _BankPageState extends State<BankPage> {
  final controller = Get.find<BankController>();
  final nameController = TextEditingController();

  @override
  void dispose() {
    nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Obx(
    () => MasterDataList<Bank>(
      title: 'Banks',
      singular: 'Bank',
      emptyMessage: 'Add a bank to use it in your accounts.',
      icon: Icons.account_balance_outlined,
      useGestureActions: true,
      items: controller.banks.toList(),
      loading: controller.isLoading.value,
      idOf: (x) => x.id,
      nameOf: (x) => x.name,

      onAdd: _addBank,
      onEdit: _editBank,
      onDelete: _confirmDelete,
      onReorder: controller.reorderBanks,
    ),
  );

  void _addBank() {
    nameController.clear();
    _showBankDialog('Add Bank');
  }

  void _editBank(Bank bank) {
    nameController.text = bank.name;
    _showBankDialog('Edit Bank', bank: bank);
  }

  void _confirmDelete(Bank bank) {
    Get.dialog(
      AlertDialog(
        title: const Text('Delete Bank'),
        content: Text('Are you sure you want to delete "${bank.name}"?'),
        actions: [
          TextButton(onPressed: Get.back, child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              controller.deleteBank(bank);
              Get.back();
            },
            child: Text(
              'Delete',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }

  void _showBankDialog(String title, {Bank? bank}) {
    final formKey = GlobalKey<FormState>();
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: nameController,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Bank name',
              hintText: 'e.g., City Bank, bKash',
              border: OutlineInputBorder(),
            ),
            validator: (v) =>
                v == null || v.trim().isEmpty ? 'Bank name is required' : null,
            onFieldSubmitted: (_) {
              if (formKey.currentState!.validate()) {
                _saveBank(dialogContext, bank);
              }
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                _saveBank(dialogContext, bank);
              }
            },
            child: Text(bank == null ? 'Add' : 'Update'),
          ),
        ],
      ),
    );
  }

  void _saveBank(BuildContext dialogContext, Bank? bank) {
    final name = nameController.text.trim();
    if (bank == null) {
      controller.addBank(name);
    } else {
      controller.updateBank(id: bank.id, name: name);
    }
    Navigator.pop(dialogContext);
  }
}
