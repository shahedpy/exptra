import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_database.dart';
import '../../data/repositories/account_type_repository.dart';

class BackupPreview {
  final int version;
  final DateTime? exportedAt;
  final Map<String, List<Map<String, dynamic>>> _tables;

  BackupPreview._(this.version, this.exportedAt, this._tables);

  int _activeCount(String table) =>
      _tables[table]!.where((row) => row['isDeleted'] != true).length;

  int get accountCount => _activeCount('accounts');
  int get transactionCount => [
    'expenses',
    'incomes',
    'lends',
    'borrows',
    'transfers',
    'lendRepayments',
    'borrowRepayments',
    'adjustments',
  ].fold(0, (sum, table) => sum + _activeCount(table));
}

class DatabaseBackupService {
  Future<File> createBackupFile(
    AppDatabase database, {
    String? outputPath,
  }) async {
    final tempDir = outputPath == null ? await getTemporaryDirectory() : null;
    final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final backupPath =
        outputPath ?? p.join(tempDir!.path, 'exptra-backup-$timestamp.exptra');

    final backupPayload = await database.transaction(() => _export(database));
    final backupFile = File(backupPath);
    await backupFile.writeAsString(jsonEncode(backupPayload));
    return backupFile;
  }

  Future<Map<String, dynamic>> _export(AppDatabase database) async {
    final categories = await database.select(database.expenseCategories).get();
    final incomeSources = await database.select(database.incomeSources).get();
    final expenses = await database.select(database.expenses).get();
    final incomes = await database.select(database.incomes).get();
    final lends = await database.select(database.lends).get();
    final borrows = await database.select(database.borrows).get();
    final accounts = await database.select(database.accounts).get();
    final accountTypes = await database.select(database.accountTypes).get();
    final banks = await database.select(database.banks).get();
    final transfers = await database.select(database.accountTransfers).get();
    final snapshots = await database
        .select(database.accountBalanceSnapshots)
        .get();
    final adjustments = await database
        .select(database.balanceAdjustments)
        .get();
    final lendRepayments = await database.select(database.lendRepayments).get();
    final borrowRepayments = await database
        .select(database.borrowRepayments)
        .get();

    return {
      'version': 4,
      'exportedAt': DateTime.now().toIso8601String(),
      'banks': banks
          .map(
            (bank) => {
              'id': bank.id,
              'name': bank.name,
              'sortOrder': bank.sortOrder,
              'isDeleted': bank.isDeleted,
            },
          )
          .toList(),
      'accounts': accounts.map((e) => e.toJson()).toList(),
      'accountTypes': accountTypes.map((e) => e.toJson()).toList(),
      'transfers': transfers.map((e) => e.toJson()).toList(),
      'snapshots': snapshots.map((e) => e.toJson()).toList(),
      'adjustments': adjustments.map((e) => e.toJson()).toList(),
      'lendRepayments': lendRepayments.map((e) => e.toJson()).toList(),
      'borrowRepayments': borrowRepayments.map((e) => e.toJson()).toList(),
      'categories': categories
          .map(
            (category) => {
              'id': category.id,
              'name': category.name,
              'color': category.color,
              'sortOrder': category.sortOrder,
              'isDeleted': category.isDeleted,
            },
          )
          .toList(),
      'incomeSources': incomeSources
          .map(
            (source) => {
              'id': source.id,
              'name': source.name,
              'color': source.color,
              'sortOrder': source.sortOrder,
              'isDeleted': source.isDeleted,
            },
          )
          .toList(),
      'expenses': expenses
          .map(
            (expense) => {
              'id': expense.id,
              'accountId': expense.accountId,
              'categoryId': expense.categoryId,
              'amount': expense.amount,
              'note': expense.note,
              'expenseDate': expense.expenseDate.toIso8601String(),
              'isDeleted': expense.isDeleted,
              'createdAt': expense.createdAt.toIso8601String(),
            },
          )
          .toList(),
      'incomes': incomes
          .map(
            (income) => {
              'id': income.id,
              'accountId': income.accountId,
              'amount': income.amount,
              'sourceId': income.sourceId,
              'source': income.source,
              'note': income.note,
              'incomeDate': income.incomeDate.toIso8601String(),
              'isDeleted': income.isDeleted,
              'createdAt': income.createdAt.toIso8601String(),
            },
          )
          .toList(),
      'lends': lends
          .map(
            (lend) => {
              'id': lend.id,
              'accountId': lend.accountId,
              'personName': lend.personName,
              'amount': lend.amount,
              'note': lend.note,
              'lendDate': lend.lendDate.toIso8601String(),
              'isSettled': lend.isSettled,
              'isDeleted': lend.isDeleted,
              'createdAt': lend.createdAt.toIso8601String(),
            },
          )
          .toList(),
      'borrows': borrows
          .map(
            (borrow) => {
              'id': borrow.id,
              'accountId': borrow.accountId,
              'personName': borrow.personName,
              'amount': borrow.amount,
              'note': borrow.note,
              'borrowDate': borrow.borrowDate.toIso8601String(),
              'isSettled': borrow.isSettled,
              'isDeleted': borrow.isDeleted,
              'createdAt': borrow.createdAt.toIso8601String(),
            },
          )
          .toList(),
    };
  }

  Future<void> restoreBackupFromPath({
    required String backupPath,
    required AppDatabase database,
  }) async {
    final preview = await readBackup(backupPath);
    await restoreBackup(preview, database);
  }

  Future<BackupPreview> readBackup(String path) async {
    final decoded = jsonDecode(await File(path).readAsString());
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Choose an EXPTRA backup file.');
    }
    final version = decoded['version'] ?? 1;
    if (version is! int || version < 1 || version > 4) {
      throw const FormatException('Unsupported backup version.');
    }
    // Early v1 exports only contained categories and expenses.
    const requiredSince = {
      'categories': 1,
      'expenses': 1,
      'incomeSources': 2,
      'incomes': 2,
      'lends': 2,
      'borrows': 2,
      'accounts': 2,
      'transfers': 2,
      'snapshots': 2,
      'adjustments': 2,
      'lendRepayments': 2,
      'borrowRepayments': 2,
      'banks': 3,
      'accountTypes': 4,
    };
    final tables = <String, List<Map<String, dynamic>>>{};
    for (final entry in requiredSince.entries) {
      final key = entry.key;
      if (!decoded.containsKey(key) && version < entry.value) {
        tables[key] = [];
        continue;
      }
      final rows = decoded[key];
      if (rows is! List || rows.any((row) => row is! Map<String, dynamic>)) {
        throw FormatException('Missing or invalid backup records for $key.');
      }
      tables[key] = rows.cast<Map<String, dynamic>>();
    }
    final timestamp = decoded['exportedAt'];
    return BackupPreview._(
      version,
      timestamp is String ? DateTime.tryParse(timestamp)?.toLocal() : null,
      tables,
    );
  }

  Future<void> restoreBackup(BackupPreview backup, AppDatabase database) async {
    final tables = backup._tables;
    await database.transaction(() async {
      await database.deleteAllRows();

      for (final item in tables['accountTypes']!) {
        await database
            .into(database.accountTypes)
            .insert(AccountType.fromJson(item).toCompanion(true));
      }
      final typeRepository = AccountTypeRepository(database);
      await typeRepository.seedDefaultsIfEmpty();

      for (final item in tables['banks']!) {
        await database
            .into(database.banks)
            .insert(
              BanksCompanion.insert(
                id: item['id'] as String,
                name: item['name'] as String,
                sortOrder: Value(item['sortOrder'] as int? ?? 0),
                isDeleted: Value(item['isDeleted'] as bool? ?? false),
              ),
            );
      }

      for (final item in tables['accounts']!) {
        final data = Map<String, dynamic>.from(item);
        final savedId = data['accountTypeId'] as String?;
        final savedType = savedId == null
            ? null
            : await (database.select(
                database.accountTypes,
              )..where((t) => t.id.equals(savedId))).getSingleOrNull();
        final type =
            savedType ??
            await typeRepository.resolveLegacy(
              data['type'] as String? ?? 'Other',
            );
        data['accountTypeId'] = type.id;
        data['type'] = type.name;
        await database
            .into(database.accounts)
            .insert(Account.fromJson(data).toCompanion(true));
      }
      if (backup.version < 3) await _restoreLegacyBanks(database);

      for (final item in tables['categories']!) {
        await database
            .into(database.expenseCategories)
            .insert(
              ExpenseCategoriesCompanion.insert(
                id: item['id'] as String,
                name: item['name'] as String,
                color: Value(item['color'] as int?),
                sortOrder: Value(item['sortOrder'] as int? ?? 0),
                isDeleted: Value(item['isDeleted'] as bool? ?? false),
              ),
            );
      }

      for (final item in tables['expenses']!) {
        await database
            .into(database.expenses)
            .insert(
              ExpensesCompanion.insert(
                id: item['id'] as String,
                categoryId: item['categoryId'] as String,
                amount: (item['amount'] as num).toDouble(),
                accountId: Value(item['accountId'] as String?),
                note: Value(item['note'] as String?),
                expenseDate: DateTime.parse(item['expenseDate'] as String),
                isDeleted: Value(item['isDeleted'] as bool? ?? false),
                createdAt: Value(
                  item['createdAt'] != null
                      ? DateTime.parse(item['createdAt'] as String)
                      : DateTime.now(),
                ),
              ),
            );
      }

      for (final item in tables['incomeSources']!) {
        await database
            .into(database.incomeSources)
            .insert(
              IncomeSourcesCompanion.insert(
                id: item['id'] as String,
                name: item['name'] as String,
                color: Value(item['color'] as int?),
                sortOrder: Value(item['sortOrder'] as int? ?? 0),
                isDeleted: Value(item['isDeleted'] as bool? ?? false),
              ),
            );
      }

      final legacySourceMap = <String, String>{};

      for (final item in tables['incomes']!) {
        String? sourceId = item['sourceId'] as String?;
        final sourceName = (item['source'] as String?)?.trim();

        if (backup.version == 1 &&
            (sourceId == null || sourceId.isEmpty) &&
            sourceName != null &&
            sourceName.isNotEmpty) {
          final existingId = legacySourceMap[sourceName];
          if (existingId != null) {
            sourceId = existingId;
          } else {
            final generatedId =
                'legacy-${sourceName.toLowerCase().replaceAll(' ', '-')}-${legacySourceMap.length + 1}';
            legacySourceMap[sourceName] = generatedId;
            sourceId = generatedId;
            await database
                .into(database.incomeSources)
                .insert(
                  IncomeSourcesCompanion.insert(
                    id: generatedId,
                    name: sourceName,
                    color: const Value(0xFF4CAF50),
                  ),
                );
          }
        }

        await database
            .into(database.incomes)
            .insert(
              IncomesCompanion.insert(
                id: item['id'] as String,
                amount: (item['amount'] as num).toDouble(),
                accountId: Value(item['accountId'] as String?),
                sourceId: Value(sourceId),
                source: Value(item['source'] as String?),
                note: Value(item['note'] as String?),
                incomeDate: DateTime.parse(item['incomeDate'] as String),
                isDeleted: Value(item['isDeleted'] as bool? ?? false),
                createdAt: Value(
                  item['createdAt'] != null
                      ? DateTime.parse(item['createdAt'] as String)
                      : DateTime.now(),
                ),
              ),
            );
      }

      for (final item in tables['lends']!) {
        await database
            .into(database.lends)
            .insert(
              LendsCompanion.insert(
                id: item['id'] as String,
                personName: item['personName'] as String,
                amount: (item['amount'] as num).toDouble(),
                accountId: Value(item['accountId'] as String?),
                note: Value(item['note'] as String?),
                lendDate: DateTime.parse(item['lendDate'] as String),
                isSettled: Value(item['isSettled'] as bool? ?? false),
                isDeleted: Value(item['isDeleted'] as bool? ?? false),
                createdAt: Value(
                  item['createdAt'] != null
                      ? DateTime.parse(item['createdAt'] as String)
                      : DateTime.now(),
                ),
              ),
            );
      }

      for (final item in tables['borrows']!) {
        await database
            .into(database.borrows)
            .insert(
              BorrowsCompanion.insert(
                id: item['id'] as String,
                personName: item['personName'] as String,
                amount: (item['amount'] as num).toDouble(),
                accountId: Value(item['accountId'] as String?),
                note: Value(item['note'] as String?),
                borrowDate: DateTime.parse(item['borrowDate'] as String),
                isSettled: Value(item['isSettled'] as bool? ?? false),
                isDeleted: Value(item['isDeleted'] as bool? ?? false),
                createdAt: Value(
                  item['createdAt'] != null
                      ? DateTime.parse(item['createdAt'] as String)
                      : DateTime.now(),
                ),
              ),
            );
      }
      for (final item in tables['transfers']!) {
        await database
            .into(database.accountTransfers)
            .insert(AccountTransfer.fromJson(item).toCompanion(true));
      }
      for (final item in tables['snapshots']!) {
        await database
            .into(database.accountBalanceSnapshots)
            .insert(AccountBalanceSnapshot.fromJson(item).toCompanion(true));
      }
      for (final item in tables['adjustments']!) {
        await database
            .into(database.balanceAdjustments)
            .insert(BalanceAdjustment.fromJson(item).toCompanion(true));
      }
      for (final item in tables['lendRepayments']!) {
        await database
            .into(database.lendRepayments)
            .insert(LendRepayment.fromJson(item).toCompanion(true));
      }
      for (final item in tables['borrowRepayments']!) {
        await database
            .into(database.borrowRepayments)
            .insert(BorrowRepayment.fromJson(item).toCompanion(true));
      }
    });
  }

  Future<void> _restoreLegacyBanks(AppDatabase database) async {
    final existingNames = {
      for (final bank in await database.select(database.banks).get()) bank.name,
    };
    final accounts = await database.select(database.accounts).get();
    var sortOrder = existingNames.length;
    for (final account in accounts) {
      final name = account.institutionName.trim();
      if (name.isEmpty || !existingNames.add(name)) continue;
      await database
          .into(database.banks)
          .insert(
            BanksCompanion.insert(
              id: 'legacy-bank-${account.id}',
              name: name,
              sortOrder: Value(sortOrder++),
            ),
          );
    }
  }
}
