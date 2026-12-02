import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:exptra/core/db/app_database.dart';
import 'package:exptra/core/db/database_backup_service.dart';
import 'package:exptra/data/models/account_type_defaults.dart';
import 'package:exptra/data/repositories/account_type_repository.dart';
import 'package:exptra/data/repositories/accounting_repository.dart';
import 'package:exptra/data/repositories/income_repository.dart';
import 'package:exptra/data/repositories/expense_repository.dart';
import 'package:exptra/data/repositories/lend_repository.dart';
import 'package:exptra/data/repositories/borrow_repository.dart';
import 'package:exptra/data/services/financial_calculator.dart';

void main() {
  late AppDatabase db;
  late AccountingRepository accounting;
  final day1 = DateTime(2026, 8, 7);
  final day2 = DateTime(2026, 9, 24);

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    accounting = AccountingRepository(db);
  });
  tearDown(() async => db.close());

  Future<Account> account(String name, double opening) async {
    await accounting.saveAccount(
      institutionName: 'Test Bank',
      name: name,
      type: 'Savings',
      openingBalance: opening,
      openingBalanceDate: day1,
    );
    return (await accounting.accounts()).firstWhere((a) => a.name == name);
  }

  test('income, expense, transfer, and dated balances', () async {
    final a = await account('A', 10000);
    final b = await account('B', 5000);
    await db
        .into(db.expenseCategories)
        .insert(ExpenseCategoriesCompanion.insert(id: 'cat', name: 'Rent'));
    await IncomeRepository(
      db,
    ).insertIncome(amount: 5000, accountId: a.id, date: day2, source: 'Salary');
    await ExpenseRepository(db).insertExpense(
      categoryId: 'cat',
      amount: 3000,
      accountId: a.id,
      date: day2,
    );
    var calc = await accounting.calculator();
    expect(calc.balanceOf(a), 1200000);
    expect(calc.balanceOf(a, through: day1), 1000000);
    await accounting.transfer(
      fromId: a.id,
      toId: b.id,
      amount: 2000,
      date: day2,
    );
    calc = await accounting.calculator();
    expect(calc.balanceOf(a), 1000000);
    expect(calc.balanceOf(b), 700000);
    expect(calc.position().netWorth, 1700000);
    final comparison = calc.compare(day1, day2);
    expect(comparison.change, 200000);
    expect(comparison.transfers, 200000);
    expect(comparison.unexplained, 0);
    final income = (await db.select(db.incomes).get()).single;
    await IncomeRepository(db).softDelete(income.id);
    calc = await accounting.calculator();
    expect(calc.balanceOf(a), 500000);
  });

  test(
    'opening day includes earlier entries and excludes the previous day',
    () async {
      final id = await accounting.saveAccount(
        institutionName: '',
        name: 'Wallet',
        type: 'Cash',
        openingBalance: 100,
        openingBalanceDate: day1.add(const Duration(hours: 15)),
      );
      final cash = (await accounting.accounts()).single;
      final repo = IncomeRepository(db);
      await repo.insertIncome(amount: 5, date: day1, accountId: id);
      await repo.insertIncome(
        amount: 8,
        date: day1.subtract(const Duration(days: 1)),
        accountId: id,
      );
      final calc = await accounting.calculator();
      expect(calc.statementEntries(cash).single.amount, 500);
      expect(calc.balanceOf(cash, through: day1), 10500);
    },
  );

  test('invalid transfer cannot change either account balance', () async {
    final a = await account('A', 100), b = await account('B', 0);
    Future<void> transfer({
      String? to,
      double amount = 1,
      double fee = 0,
      DateTime? date,
    }) => accounting.transfer(
      fromId: a.id,
      toId: to ?? b.id,
      amount: amount,
      fee: fee,
      date: date ?? day1,
    );
    for (final value in [0.001, double.nan, double.infinity]) {
      await expectLater(transfer(amount: value), throwsArgumentError);
    }
    await expectLater(transfer(fee: double.nan), throwsArgumentError);
    await expectLater(transfer(to: a.id), throwsArgumentError);
    await expectLater(transfer(to: 'missing'), throwsArgumentError);
    await expectLater(
      transfer(date: day1.subtract(const Duration(days: 1))),
      throwsArgumentError,
    );
    await accounting.archiveAccount(b.id, true);
    await expectLater(transfer(), throwsArgumentError);
    expect(await db.select(db.accountTransfers).get(), isEmpty);
  });

  test('lend and borrow partial repayments preserve net worth', () async {
    final cash = await account('Cash', 20000);
    await LendRepository(db).insertLend(
      personName: 'Jabed',
      amount: 5000,
      accountId: cash.id,
      date: DateTime(2026, 9, 24, 15),
    );
    var calc = await accounting.calculator();
    final lend = (await db.select(db.lends).get()).single;
    expect(calc.balanceOf(cash), 1500000);
    expect(calc.outstandingLend(lend), 500000);
    expect(calc.position().netWorth, 2000000);
    await accounting.repayLend(
      lendId: lend.id,
      accountId: cash.id,
      amount: 2000,
      date: day2,
    );
    calc = await accounting.calculator();
    expect(calc.balanceOf(cash), 1700000);
    expect(calc.outstandingLend(lend), 300000);
    expect(calc.position().netWorth, 2000000);
    // A midnight repayment can belong to the same business day as the loan.
    await LendRepository(db).updateLend(
      id: lend.id,
      personName: lend.personName,
      accountId: cash.id,
      amount: lend.amount,
      date: lend.lendDate,
      note: 'Same-day repayment',
    );
    await BorrowRepository(db).insertBorrow(
      personName: 'Rahim',
      amount: 5000,
      accountId: cash.id,
      date: day2,
    );
    final borrow = (await db.select(db.borrows).get()).single;
    calc = await accounting.calculator();
    expect(calc.balanceOf(cash), 2200000);
    expect(calc.outstandingBorrow(borrow), 500000);
    expect(calc.position().netWorth, 2000000);
    await accounting.repayBorrow(
      borrowId: borrow.id,
      accountId: cash.id,
      amount: 2000,
      date: day2,
    );
    calc = await accounting.calculator();
    expect(calc.balanceOf(cash), 2000000);
    expect(calc.outstandingBorrow(borrow), 300000);
    final repayments = calc
        .entriesFor(cash.id)
        .where((e) => e.title.endsWith('repayment'));
    expect(
      repayments.map((e) => e.person),
      unorderedEquals(['Rahim', 'Jabed']),
    );
    expect(calc.position().netWorth, 2000000);
    await expectLater(
      accounting.repayBorrow(
        borrowId: borrow.id,
        accountId: cash.id,
        amount: 4000,
        date: day2,
      ),
      throwsArgumentError,
    );
  });

  test(
    'deleting loans removes their repayments from balances and reports',
    () async {
      final cash = await account('Cash', 10000);
      final lendRepository = LendRepository(db);
      final borrowRepository = BorrowRepository(db);
      await lendRepository.insertLend(
        personName: 'Jabed',
        amount: 1000,
        accountId: cash.id,
        date: day2,
      );
      await borrowRepository.insertBorrow(
        personName: 'Rahim',
        amount: 2000,
        accountId: cash.id,
        date: day2,
      );
      final lend = (await lendRepository.getAllLends()).single;
      final borrow = (await borrowRepository.getAllBorrows()).single;
      await expectLater(
        accounting.repayLend(
          lendId: lend.id,
          accountId: 'missing',
          amount: 300,
          date: day2,
        ),
        throwsArgumentError,
      );
      await accounting.archiveAccount(cash.id, true);
      await expectLater(
        accounting.repayBorrow(
          borrowId: borrow.id,
          accountId: cash.id,
          amount: 500,
          date: day2,
        ),
        throwsArgumentError,
      );
      await accounting.archiveAccount(cash.id, false);
      await accounting.repayLend(
        lendId: lend.id,
        accountId: cash.id,
        amount: 300,
        date: day2,
      );
      await accounting.repayBorrow(
        borrowId: borrow.id,
        accountId: cash.id,
        amount: 500,
        date: day2,
      );
      var calc = await accounting.calculator();
      expect(calc.compare(day1, day2).lendRepayments, 30000);
      expect(calc.compare(day1, day2).borrowRepayments, 50000);

      await lendRepository.softDelete(lend.id);
      await borrowRepository.softDelete(borrow.id);
      calc = await accounting.calculator();
      expect(calc.balanceOf(cash), 1000000);
      expect(calc.position().receivables, 0);
      expect(calc.position().liabilities, 0);
      expect(calc.compare(day1, day2).lendRepayments, 0);
      expect(calc.compare(day1, day2).borrowRepayments, 0);
    },
  );

  test('balance check is passive until explicit adjustment', () async {
    final a = await account('A', 10000);
    final snapshot = await accounting.recordSnapshot(
      accountId: a.id,
      date: day2,
      actual: 10535,
      note: 'Bank balance',
    );
    expect(Money.cents(snapshot.difference), 53500);
    expect((await accounting.calculator()).balanceOf(a), 1000000);
    final attempts = await Future.wait(
      List.generate(2, (_) async {
        try {
          await accounting.adjustSnapshot(snapshot);
          return true;
        } on StateError {
          return false;
        }
      }),
    );
    expect(attempts, unorderedEquals([true, false]));
    expect((await accounting.calculator()).balanceOf(a), 1053500);
    await expectLater(accounting.adjustSnapshot(snapshot), throwsStateError);
  });

  test(
    'clear is atomic and a backup round trip restores every table',
    () async {
      await db.customStatement('PRAGMA foreign_keys = ON');
      final cash = await account('Wallet', 10000);
      final savings = await account('Savings', 5000);
      final types = AccountTypeRepository(db);
      await types.create(
        name: 'Custom type',
        classification: AccountTypeClass.other,
        requiresInstitution: false,
      );
      await types.update(
        id: 'system-savings',
        name: 'Renamed savings',
        classification: AccountTypeClass.liquid,
        requiresInstitution: true,
      );
      await db
          .into(db.banks)
          .insert(BanksCompanion.insert(id: 'bank', name: 'Test Bank'));
      await db
          .into(db.expenseCategories)
          .insert(
            ExpenseCategoriesCompanion.insert(id: 'category', name: 'Rent'),
          );
      await db
          .into(db.incomeSources)
          .insert(IncomeSourcesCompanion.insert(id: 'source', name: 'Salary'));
      await IncomeRepository(db).insertIncome(
        amount: 500,
        accountId: cash.id,
        date: day2,
        sourceId: 'source',
      );
      await ExpenseRepository(db).insertExpense(
        categoryId: 'category',
        amount: 100,
        accountId: cash.id,
        date: day2,
      );
      await accounting.transfer(
        fromId: cash.id,
        toId: savings.id,
        amount: 200,
        date: day2,
      );
      final lendRepository = LendRepository(db);
      await lendRepository.insertLend(
        personName: 'Lend contact',
        amount: 300,
        accountId: cash.id,
        date: day2,
      );
      await accounting.repayLend(
        lendId: (await lendRepository.getAllLends()).single.id,
        accountId: cash.id,
        amount: 100,
        date: day2,
      );
      final borrowRepository = BorrowRepository(db);
      await borrowRepository.insertBorrow(
        personName: 'Borrow contact',
        amount: 400,
        accountId: cash.id,
        date: day2,
      );
      await accounting.repayBorrow(
        borrowId: (await borrowRepository.getAllBorrows()).single.id,
        accountId: cash.id,
        amount: 100,
        date: day2,
      );
      final snapshot = await accounting.recordSnapshot(
        accountId: cash.id,
        date: day2,
        actual: 12000,
      );
      await accounting.adjustSnapshot(snapshot);

      final dir = await Directory.systemTemp.createTemp('exptra-roundtrip-');
      addTearDown(() => dir.delete(recursive: true));
      final service = DatabaseBackupService();
      final file = await service.createBackupFile(
        db,
        outputPath: '${dir.path}/full.exptra',
      );
      final before = {
        for (final table in db.allTables) table: await db.select(table).get(),
      };
      expect(before.values, everyElement(isNotEmpty));
      await db.customStatement('''
      CREATE TRIGGER block_clear BEFORE DELETE ON banks
      BEGIN SELECT RAISE(ABORT, 'Cannot delete bank'); END
    ''');
      await expectLater(db.clearAllData(), throwsException);
      for (final entry in before.entries) {
        expect(await db.select(entry.key).get(), unorderedEquals(entry.value));
      }

      await db.customStatement('DROP TRIGGER block_clear');
      await db.clearAllData();
      for (final table in before.keys.where(
        (table) => table != db.accountTypes,
      )) {
        expect(
          await db.select(table).get(),
          isEmpty,
          reason: table.actualTableName,
        );
      }
      expect(
        (await types.all()).map((type) => type.name),
        orderedEquals(defaultAccountTypes.map((type) => type.name)),
      );
      final preview = await service.readBackup(file.path);
      expect(preview.accountCount, 2);
      expect(preview.transactionCount, 8);
      await service.restoreBackup(preview, db);
      for (final entry in before.entries) {
        expect(
          await db.select(entry.key).get(),
          unorderedEquals(entry.value),
          reason: entry.key.actualTableName,
        );
      }
    },
  );

  test(
    'current backup restores accounts and transfer; v1 stays unassigned',
    () async {
      final a = await account('A', 10000);
      final b = await account('B', 0);
      await accounting.transfer(
        fromId: a.id,
        toId: b.id,
        amount: 500,
        date: day2,
      );
      final temp = await Directory.systemTemp.createTemp('exptra-test-');
      try {
        final service = DatabaseBackupService();
        final file = await service.createBackupFile(
          db,
          outputPath: '${temp.path}/new.exptra',
        );
        final payload =
            jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        expect(payload['version'], 4);
        await db.clearAllData();
        expect(await accounting.accounts(), isEmpty);
        expect(await file.exists(), isTrue);
        await service.restoreBackupFromPath(
          backupPath: file.path,
          database: db,
        );
        expect((await accounting.calculator()).position().netWorth, 1000000);
        expect((await db.select(db.accountTransfers).get()).length, 1);
        final oldFile = File('${temp.path}/old.exptra');
        await oldFile.writeAsString(
          jsonEncode({
            'version': 1,
            'categories': [
              {'id': 'cat', 'name': 'Rent'},
            ],
            'expenses': [
              {
                'id': 'expense',
                'categoryId': 'cat',
                'amount': 100.0,
                'expenseDate': day2.toIso8601String(),
              },
            ],
            'incomes': [
              {
                'id': 'income',
                'amount': 1000.0,
                'incomeDate': day2.toIso8601String(),
              },
            ],
          }),
        );
        await service.restoreBackupFromPath(
          backupPath: oldFile.path,
          database: db,
        );
        expect((await accounting.accounts()).isEmpty, true);
        expect((await db.select(db.incomes).get()).single.accountId, isNull);
        expect((await db.select(db.expenses).get()).single.accountId, isNull);
      } finally {
        await temp.delete(recursive: true);
      }
    },
  );

  test('damaged backups leave the existing accounts untouched', () async {
    final a = await account('Wallet', 100);
    final dir = await Directory.systemTemp.createTemp('exptra-restore-');
    addTearDown(() => dir.delete(recursive: true));
    final service = DatabaseBackupService();
    final file = await service.createBackupFile(
      db,
      outputPath: '${dir.path}/test.exptra',
    );
    final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    final preview = await service.readBackup(file.path);
    expect(preview.accountCount, 1);
    expect(preview.transactionCount, 0);
    expect(preview.exportedAt, isNotNull);
    for (final invalid in [
      {...data}..remove('incomes'),
      {...data, 'accounts': 'invalid'},
      {
        ...data,
        'expenses': [null],
      },
      {
        ...data,
        'incomes': [
          {'id': 'missing-fields'},
        ],
      },
      {...data, 'version': 5},
    ]) {
      await file.writeAsString(jsonEncode(invalid));
      await expectLater(
        service.restoreBackupFromPath(backupPath: file.path, database: db),
        throwsA(anything),
      );
      expect(await accounting.accounts(), [a]);
    }
    // The confirmed preview restores exactly the data the user inspected.
    await db.clearAllData();
    await service.restoreBackup(preview, db);
    expect(await accounting.accounts(), [a]);
  });

  test('v1 schema migrates without assigning old income', () async {
    await db.close();
    db = AppDatabase.forTesting(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(
            'CREATE TABLE expense_categories (id TEXT NOT NULL PRIMARY KEY, name TEXT NOT NULL, color INTEGER, sort_order INTEGER NOT NULL DEFAULT 0, is_deleted INTEGER NOT NULL DEFAULT 0)',
          );
          raw.execute(
            'CREATE TABLE income_sources (id TEXT NOT NULL PRIMARY KEY, name TEXT NOT NULL, color INTEGER, sort_order INTEGER NOT NULL DEFAULT 0, is_deleted INTEGER NOT NULL DEFAULT 0)',
          );
          raw.execute(
            'CREATE TABLE expenses (id TEXT NOT NULL PRIMARY KEY, category_id TEXT NOT NULL, amount REAL NOT NULL, note TEXT, expense_date INTEGER NOT NULL, is_deleted INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL DEFAULT (strftime(\'%s\', \'now\')))',
          );
          raw.execute(
            'CREATE TABLE incomes (id TEXT NOT NULL PRIMARY KEY, amount REAL NOT NULL, source_id TEXT, source TEXT, note TEXT, income_date INTEGER NOT NULL, is_deleted INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL DEFAULT (strftime(\'%s\', \'now\')))',
          );
          raw.execute(
            'CREATE TABLE lends (id TEXT NOT NULL PRIMARY KEY, person_name TEXT NOT NULL, amount REAL NOT NULL, note TEXT, lend_date INTEGER NOT NULL, is_settled INTEGER NOT NULL DEFAULT 0, is_deleted INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL DEFAULT (strftime(\'%s\', \'now\')))',
          );
          raw.execute(
            'CREATE TABLE borrows (id TEXT NOT NULL PRIMARY KEY, person_name TEXT NOT NULL, amount REAL NOT NULL, note TEXT, borrow_date INTEGER NOT NULL, is_settled INTEGER NOT NULL DEFAULT 0, is_deleted INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL DEFAULT (strftime(\'%s\', \'now\')))',
          );
          raw.execute(
            "INSERT INTO incomes (id,amount,income_date) VALUES ('legacy',123.45,1788739200)",
          );
          raw.execute('PRAGMA user_version = 1');
        },
      ),
    );
    accounting = AccountingRepository(db);
    final rows = await db.select(db.incomes).get();
    expect(rows.single.amount, 123.45);
    expect(rows.single.accountId, isNull);
    expect(await accounting.accounts(), isEmpty);
  });
}
