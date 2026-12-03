import 'dart:async';

import '../accounts/account_controller.dart';
import '../bank/bank_controller.dart';
import '../account_type/account_type_controller.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/db/app_database.dart';
import '../../core/db/database_backup_service.dart';
import '../../core/routes/app_routes.dart';
import '../../core/utils/helpers.dart';
import '../reports/report_page.dart';
import '../expense_category/expense_category_controller.dart';
import '../income_source/income_source_controller.dart';
import '../income_expense/expense_controller.dart';
import '../income_expense/income_controller.dart';
import '../lend_borrow/lend_borrow_controller.dart';

enum _ClearDataAction { backup, clear }

class MorePage extends StatefulWidget {
  const MorePage({super.key});

  @override
  State<MorePage> createState() => _MorePageState();
}

class _MorePageState extends State<MorePage> {
  late final Future<PackageInfo> _packageInfoFuture;
  bool _dataActionInProgress = false;

  @override
  void initState() {
    super.initState();
    _packageInfoFuture = PackageInfo.fromPlatform();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _section(context, 'Insights', [
            _item(
              context,
              Icons.bar_chart_rounded,
              'Reports',
              'Financial insights and history',
              () => Get.to(() => const ReportPage()),
            ),
          ]),
          const SizedBox(height: 20),
          _section(context, 'Management', [
            _item(
              context,
              Icons.tune_rounded,
              'Manage lists',
              'Categories, sources, banks and account types',
              () => Get.toNamed(AppRoutes.manageLists),
            ),
          ]),
          const SizedBox(height: 20),
          _section(context, 'Data', [
            _item(
              context,
              Icons.backup_outlined,
              'Backup data',
              'Export your EXPTRA data',
              _dataActionInProgress
                  ? null
                  : () => _runDataAction(_backupData),
            ),
            _item(
              context,
              Icons.restore_outlined,
              'Restore data',
              'Import a saved backup',
              _dataActionInProgress
                  ? null
                  : () => _runDataAction(_restoreData),
            ),
            _item(
              context,
              Icons.delete_outline_rounded,
              'Clear all data',
              'Start over on this device',
              _dataActionInProgress
                  ? null
                  : () => _runDataAction(_clearData),
              destructive: true,
            ),
          ]),
          const SizedBox(height: 20),
          Text(
            'About',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            color: theme.colorScheme.surfaceContainerLow,
            elevation: 0,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                const ListTile(
                  leading: Icon(Icons.person_outline),
                  title: Text('Concept • Code • Design'),
                  subtitle: Text('Shahed Mohammad Hridoy'),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('App Version'),
                  subtitle: FutureBuilder<PackageInfo>(
                    future: _packageInfoFuture,
                    builder: (_, snapshot) => Text(
                      snapshot.hasData ? snapshot.data!.version : 'Unavailable',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String title, List<Widget> items) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          color: theme.colorScheme.surfaceContainerLow,
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 56),
                items[i],
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _item(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    VoidCallback? action, {
    bool destructive = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon, color: destructive ? colors.error : colors.primary),
      title: Text(
        title,
        style: destructive ? TextStyle(color: colors.error) : null,
      ),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
      enabled: action != null,
      onTap: action,
    );
  }

  Future<void> _runDataAction(Future<void> Function() action) async {
    if (_dataActionInProgress) return;
    setState(() => _dataActionInProgress = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _dataActionInProgress = false);
    }
  }

  Future<void> _backupData() async {
    try {
      final backupService = DatabaseBackupService();
      final db = Get.find<AppDatabase>();
      final backupFile = await backupService.createBackupFile(db);
      if (!mounted) return;

      final box = context.findRenderObject() as RenderBox?;
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [XFile(backupFile.path)],
          sharePositionOrigin: box != null && box.hasSize
              ? box.localToGlobal(Offset.zero) & box.size
              : null,
        ),
      );

      if (mounted && result.status != ShareResultStatus.dismissed) {
        Get.snackbar(
          'Backup Ready',
          'Keep the backup file to restore it later.',
        );
      }
    } catch (e) {
      Get.snackbar('Backup Failed', 'Could not create backup: $e');
    }
  }

  Future<void> _restoreData() async {
    try {
      // Mobile file providers may not register a MIME type for .exptra.
      final selection = await FilePicker.platform.pickFiles(type: FileType.any);
      final file = selection?.files.single;
      final path = file?.path;
      if (!mounted || file == null || path == null) return;

      final service = DatabaseBackupService();
      final preview = await service.readBackup(path);
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Restore backup?'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(file.name, style: Theme.of(context).textTheme.titleMedium),
              if (preview.exportedAt case final date?)
                Text('Exported ${DateHelper.formatDateTime(date)}'),
              Text('Accounts: ${preview.accountCount}'),
              Text('Transactions: ${preview.transactionCount}'),
              const SizedBox(height: 12),
              const Text(
                'Restoring this file replaces all data on this device.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Restore'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      await service.restoreBackup(preview, Get.find<AppDatabase>());
      await _reloadData();
      Get.snackbar('Restore Complete', 'Data restored from backup file.');
    } catch (e) {
      Get.snackbar('Restore Failed', 'Could not restore backup: $e');
    }
  }

  Future<void> _clearData() async {
    final action = await showDialog<_ClearDataAction>(
      context: context,
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          scrollable: true,
          title: const Text('Clear all data?'),
          content: const Text(
            'This permanently deletes your accounts, transactions, and custom '
            'lists on this device. The standard account types will be restored. '
            'Back up first to keep a copy.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, _ClearDataAction.backup),
              child: const Text('Back up first'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              onPressed: () => Navigator.pop(context, _ClearDataAction.clear),
              child: const Text('Clear data'),
            ),
          ],
        );
      },
    );
    if (!mounted || action == null) return;
    if (action == _ClearDataAction.backup) {
      await _backupData();
      return;
    }

    final navigator = Navigator.of(context, rootNavigator: true);
    final progress = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const PopScope<void>(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              SizedBox(width: 16),
              Expanded(child: Text('Clearing data…')),
            ],
          ),
        ),
      ),
    );
    unawaited(navigator.push(progress));
    var cleared = false;
    var title = 'Data cleared';
    var message = 'You can start adding new records.';
    try {
      await Get.find<AppDatabase>().clearAllData();
      cleared = true;
      await _reloadData();
    } catch (_) {
      if (cleared) {
        message = 'Reopen EXPTRA to refresh your screens.';
      } else {
        title = 'Could not clear data';
        message = 'Your data is still on this device.';
      }
    } finally {
      if (navigator.mounted && progress.isActive) {
        navigator.removeRoute(progress);
      }
    }
    if (mounted) Get.snackbar(title, message);
  }

  Future<void> _reloadData() async {
    if (Get.isRegistered<AccountController>()) {
      Get.find<AccountController>().snapshots.clear();
    }
    await _resolveCategoryController().loadCategories();
    await _resolveIncomeSourceController().loadIncomeSources();
    await _resolveExpenseController().loadExpenses();
    await _resolveIncomeController().loadIncomes();
    await _resolveLendBorrowController().loadEntries();
    if (Get.isRegistered<BankController>()) {
      await Get.find<BankController>().loadBanks();
    }
    if (Get.isRegistered<AccountTypeController>()) {
      await Get.find<AccountTypeController>().load();
    }
  }

  ExpenseCategoryController _resolveCategoryController() {
    if (Get.isRegistered<ExpenseCategoryController>()) {
      return Get.find<ExpenseCategoryController>();
    }
    return Get.put(ExpenseCategoryController());
  }

  IncomeSourceController _resolveIncomeSourceController() {
    if (Get.isRegistered<IncomeSourceController>()) {
      return Get.find<IncomeSourceController>();
    }
    return Get.put(IncomeSourceController());
  }

  ExpenseController _resolveExpenseController() {
    if (Get.isRegistered<ExpenseController>()) {
      return Get.find<ExpenseController>();
    }
    return Get.put(ExpenseController());
  }

  IncomeController _resolveIncomeController() {
    if (Get.isRegistered<IncomeController>()) {
      return Get.find<IncomeController>();
    }
    return Get.put(IncomeController());
  }

  LendBorrowController _resolveLendBorrowController() {
    if (Get.isRegistered<LendBorrowController>()) {
      return Get.find<LendBorrowController>();
    }
    return Get.put(LendBorrowController());
  }
}
