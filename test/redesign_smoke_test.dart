import 'package:drift/native.dart';
import 'package:exptra/core/db/app_database.dart';
import 'package:exptra/core/routes/app_routes.dart';
import 'package:exptra/core/utils/helpers.dart';
import 'package:exptra/main.dart';
import 'package:exptra/modules/accounts/account_form_page.dart';
import 'package:exptra/modules/accounts/account_controller.dart';
import 'package:exptra/modules/accounts/financial_history_page.dart';
import 'package:exptra/modules/accounts/transfer_page.dart';
import 'package:exptra/modules/account_type/account_type_controller.dart';
import 'package:exptra/modules/reports/report_page.dart';
import 'package:exptra/modules/income_expense/expense_controller.dart';
import 'package:exptra/modules/lend_borrow/lend_borrow_controller.dart';
import 'package:exptra/modules/settings/more_page.dart';
import 'package:exptra/data/repositories/accounting_repository.dart';
import 'package:exptra/data/repositories/expense_category_repository.dart';
import 'package:exptra/data/repositories/income_repository.dart';
import 'package:exptra/data/repositories/income_source_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

Future<void> _createSampleCategories(AppDatabase db) async {
  final repository = ExpenseCategoryRepository(db);
  await repository.insertCategory(name: 'Food', color: 0xFFFF6B6B);
  await repository.insertCategory(name: 'Transport', color: 0xFF4ECDC4);
}

Future<void> _saveAccountForm(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  final button = find
      .widgetWithText(FilledButton, 'Save Account')
      .hitTestable();
  await tester.scrollUntilVisible(
    button,
    120,
    scrollable: find
        .descendant(
          of: find.byType(AccountFormPage),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  late AppDatabase db;
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    Get.testMode = true;
    Get.reset();
    db = AppDatabase.forTesting(NativeDatabase.memory());
    Get.put<AppDatabase>(db);
  });
  tearDown(() async {
    await Get.delete<AppDatabase>(force: true);
    Get.reset();
    await db.close();
  });

  testWidgets('financial and management routes render on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    for (final tab in ['Inc/Exp', 'Accounts', 'Len/Bor', 'More']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$tab overflowed');
    }

    for (final label in ['Reports', 'Manage lists']) {
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$label did not render');
      Get.back();
      await tester.pumpAndSettle();
    }

    for (final page in [
      const AccountFormPage(),
      const TransferPage(),
      const ReportPage(),
    ]) {
      Get.to(() => page);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      Get.back();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('clear all data asks for confirmation and refreshes the app', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final accounting = AccountingRepository(db);
    final now = DateTime.now();
    final walletId = await accounting.saveAccount(
      institutionName: '',
      name: 'My Wallet',
      type: 'Cash',
      openingBalance: 1000,
      openingBalanceDate: DateUtils.dateOnly(now),
    );
    await accounting.recordSnapshot(
      accountId: walletId,
      date: now,
      actual: 1000,
    );
    await IncomeRepository(db).insertIncome(
      amount: 100,
      accountId: walletId,
      date: now,
      source: 'Salary',
    );
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    final accounts = Get.find<AccountController>();
    await accounts.loadSnapshots(walletId);
    expect(accounts.snapshots, isNotEmpty);

    await tester.tap(find.text('More').last);
    await tester.pumpAndSettle();
    final clear = find.text('Clear all data');
    await tester.scrollUntilVisible(
      clear.hitTestable(),
      120,
      scrollable: find.descendant(
        of: find.byType(MorePage),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(find.text('Clear all data?'), findsOneWidget);
    expect(find.text('Back up first'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await accounting.accounts(), hasLength(1));

    await tester.tap(clear);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Clear data'));
    await tester.pumpAndSettle();
    expect(find.text('Data cleared'), findsOneWidget);
    expect(await accounting.accounts(), isEmpty);
    expect(accounts.accounts, isEmpty);
    expect(accounts.snapshots, isEmpty);
    expect(accounts.latestSnapshots, isEmpty);
    expect((await db.select(db.incomes).get()), isEmpty);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dashboard').last);
    await tester.pumpAndSettle();
    expect(find.text('No transactions yet'), findsOneWidget);
  });

  testWidgets('Manage lists switches tabs and preserves each search', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 750);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _createSampleCategories(db);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('More').last);
    await tester.pumpAndSettle();
    expect(find.text('Expense Categories'), findsNothing);
    await tester.tap(find.text('Manage lists'));
    await tester.pumpAndSettle();

    final tabs = find.byType(TabBar);
    expect(tester.widget<TabBar>(tabs).isScrollable, isTrue);
    final search = find.byType(TextField);
    await tester.enterText(search, 'food');
    await tester.pumpAndSettle();
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('Transport'), findsNothing);

    for (final (label, action) in [
      ('Income Sources', 'Add Income Source'),
      ('Banks', 'Add Bank'),
      ('Account Types', 'Add Account Type'),
      ('Expense Categories', 'Add Category'),
    ]) {
      final tab = find.descendant(of: tabs, matching: find.text(label));
      await tester.ensureVisible(tab);
      await tester.pumpAndSettle();
      await tester.tap(tab);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FloatingActionButton, action), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    expect(tester.widget<TextField>(search).controller!.text, 'food');
    expect(find.text('Transport'), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.drag(find.byType(TabBarView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(FloatingActionButton, 'Add Income Source'),
      findsOneWidget,
    );
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);
  });

  testWidgets('report totals follow the selected month and grouping', (
    tester,
  ) async {
    final repo = IncomeRepository(db);
    final now = DateTime.now();
    await repo.insertIncome(amount: 100, date: DateTime(now.year, now.month));
    await repo.insertIncome(
      amount: 250,
      date: DateTime(now.year, now.month - 1),
    );
    await repo.insertIncome(
      amount: 25,
      date: DateTime(now.year, now.month - 1),
    );
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    Get.to(() => const ReportPage());
    await tester.pumpAndSettle();

    final summary = find.ancestor(
      of: find.text('Total'),
      matching: find.byType(Card),
    );
    void expectSummary(double amount, int count) {
      expect(
        find.descendant(
          of: summary,
          matching: find.text(CurrencyHelper.formatAmount(amount)),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: summary, matching: find.text(count.toString())),
        findsOneWidget,
      );
    }

    expectSummary(100, 1);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expectSummary(275, 2);

    await tester.tap(find.text('By source'));
    await tester.pumpAndSettle();
    expectSummary(275, 2);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expectSummary(0, 0);
    expect(find.text('No transactions'), findsOneWidget);

    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();
    expectSummary(375, 3);
    expect(find.text('All months'), findsOneWidget);
  });

  testWidgets('expense reports include transfer fees across all groupings', (
    tester,
  ) async {
    final repo = AccountingRepository(db);
    final day = DateTime.now();
    Future<String> addAccount(String name) => repo.saveAccount(
      institutionName: '',
      name: name,
      type: 'Cash',
      openingBalance: 100,
      openingBalanceDate: day,
    );
    final a = await addAccount('Cash'), b = await addAccount('Wallet');
    await repo.transfer(fromId: a, toId: b, amount: 20, fee: 1.25, date: day);
    await repo.transfer(fromId: b, toId: a, amount: 10, date: day);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    Get.to(() => const ReportPage());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expense'));
    await tester.pumpAndSettle();
    for (final grouping in ['Daily', 'Monthly', 'By category']) {
      await tester.tap(find.text(grouping));
      await tester.pumpAndSettle();
      final card = find.ancestor(
        of: find.text('Total'),
        matching: find.byType(Card),
      );
      expect(
        find.descendant(
          of: card,
          matching: find.text(CurrencyHelper.formatAmount(1.25)),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('1')),
        findsOneWidget,
      );
    }
    expect(find.text('Transfer fees'), findsOneWidget);
  });

  testWidgets('financial history filters reflow with larger text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    Get.to(() => const FinancialHistoryPage());
    await tester.pumpAndSettle();

    final dropdowns = find.byType(DropdownButtonFormField<String>);
    expect(
      tester.getTopLeft(dropdowns.at(0)).dy,
      tester.getTopLeft(dropdowns.at(1)).dy,
    );
    expect(
      tester.getTopLeft(dropdowns.at(2)).dy -
          tester.getBottomLeft(dropdowns.at(0)).dy,
      greaterThanOrEqualTo(12),
    );
    expect(find.widgetWithText(OutlinedButton, 'Date range'), findsOneWidget);

    tester.view.physicalSize = const Size(320, 750);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(dropdowns.at(1)).dy -
          tester.getBottomLeft(dropdowns.at(0)).dy,
      greaterThanOrEqualTo(12),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('forms can add their first category or source from empty lists', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    expect(await db.select(db.expenseCategories).get(), isEmpty);
    expect(await db.select(db.incomeSources).get(), isEmpty);

    for (final (
          formRoute,
          emptyLabel,
          manageLabel,
          addButton,
          newName,
          saveLabel,
        )
        in [
          (
            AppRoutes.addIncome,
            'No income sources yet',
            'Add income source',
            find.widgetWithText(FloatingActionButton, 'Add Income Source'),
            'Project Bonus',
            'Save Income',
          ),
          (
            AppRoutes.addExpense,
            'No categories yet',
            'Add expense category',
            find.text('Add Category'),
            'Home Repairs',
            'Save Expense',
          ),
        ]) {
      Get.toNamed(formRoute);
      await tester.pumpAndSettle();
      expect(find.text(emptyLabel), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, '25');
      await tester.tap(find.text(manageLabel));
      await tester.pumpAndSettle();
      await tester.tap(addButton);
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      await tester.enterText(
        find.descendant(of: dialog, matching: find.byType(TextField)).first,
        newName,
      );
      await tester.tap(
        find.descendant(of: dialog, matching: find.text('Add')).last,
      );
      await tester.pumpAndSettle();
      Get.back();
      await tester.pumpAndSettle();
      expect(find.text(newName), findsOneWidget);
      expect(find.text('25'), findsOneWidget);
      final save = find.text(saveLabel);
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }
    final expense = (await db.select(db.expenses).get()).single;
    final category = (await db.select(db.expenseCategories).get()).single;
    expect(expense.categoryId, category.id);
    final income = (await db.select(db.incomes).get()).single;
    final source = (await db.select(db.incomeSources).get()).single;
    expect(income.sourceId, source.id);

    Get.to(() => const AccountFormPage());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add bank'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    await tester.enterText(
      find.descendant(of: dialog, matching: find.byType(TextField)).first,
      'Test Bank',
    );
    await tester.tap(
      find.descendant(of: dialog, matching: find.text('Add')).last,
    );
    await tester.pumpAndSettle();
    Get.back();
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    expect(find.text('Test Bank'), findsWidgets);
  });

  testWidgets('add expense creates and selects the first account', (
    tester,
  ) async {
    await ExpenseCategoryRepository(
      db,
    ).insertCategory(name: 'Bills', color: 0xFF98D8C8);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    Get.toNamed(AppRoutes.addExpense);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '417');
    await tester.ensureVisible(find.byType(TextFormField).last);
    await tester.enterText(find.byType(TextFormField).last, 'Expense draft');

    await tester.ensureVisible(find.text('Add Account'));
    await tester.tap(find.text('Add Account'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountFormPage), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'My Wallet');
    await _saveAccountForm(tester);

    expect(find.text('Add Expense'), findsOneWidget);
    expect(find.text('My Wallet'), findsOneWidget);
    expect(find.text('417'), findsOneWidget);
    expect(find.text('Expense draft'), findsOneWidget);
    await tester.ensureVisible(find.text('Save Expense'));
    await tester.tap(find.text('Save Expense'));
    await tester.pumpAndSettle();

    final account = (await db.select(db.accounts).get()).single;
    final expense = (await db.select(db.expenses).get()).single;
    expect(expense.accountId, account.id);
    expect(expense.amount, 417);
    expect(expense.note, 'Expense draft');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('edit income adds an account from the searchable picker', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final accounting = AccountingRepository(db);
    final date = DateUtils.dateOnly(
      DateTime.now().subtract(const Duration(days: 10)),
    );
    await accounting.saveAccount(
      institutionName: '',
      name: 'Existing Wallet',
      type: 'Cash',
      openingBalance: 0,
      openingBalanceDate: date,
    );
    final sources = IncomeSourceRepository(db);
    await sources.insertIncomeSource(name: 'Salary', color: 0xFF4CAF50);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    final source = (await sources.getAllIncomeSources()).single;
    await IncomeRepository(db).insertIncome(
      amount: 55000,
      sourceId: source.id,
      source: source.name,
      note: 'Income draft',
      date: date,
    );
    final income = (await db.select(db.incomes).get()).single;
    Get.toNamed(AppRoutes.addIncome, arguments: income);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Select account'));
    await tester.pumpAndSettle();
    expect(find.text('Existing Wallet'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
      'missing',
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(find.text('No matching accounts'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Add Account'));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.byType(AccountFormPage), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Salary Wallet');
    await _saveAccountForm(tester);

    expect(find.text('Edit Income'), findsOneWidget);
    expect(find.text('Salary Wallet'), findsOneWidget);
    expect(find.text('55000.0'), findsOneWidget);
    expect(find.text('Income draft'), findsOneWidget);
    await tester.ensureVisible(find.text('Update Income'));
    await tester.tap(find.text('Update Income'));
    await tester.pumpAndSettle();

    final updated = (await db.select(db.incomes).get()).single;
    final calc = await accounting.calculator();
    final account = calc.accounts.singleWhere((a) => a.name == 'Salary Wallet');
    expect(updated.accountId, account.id);
    expect(updated.incomeDate, date);
    expect(account.openingBalanceDate, date);
    expect(calc.balanceOf(account), 5500000);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('Banks uses a floating add button and row gestures', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    Get.toNamed(AppRoutes.banks);
    await tester.pumpAndSettle();

    final add = find.widgetWithText(FloatingActionButton, 'Add Bank');
    expect(add, findsOneWidget);
    expect(find.text('No banks yet'), findsOneWidget);
    await tester.tap(add);
    await tester.pumpAndSettle();

    final dialog = find.byType(AlertDialog);
    final nameField = find.descendant(
      of: dialog,
      matching: find.byType(TextField),
    );
    await tester.enterText(nameField, 'City Bank');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Edit Bank'), findsNothing);
    expect(find.byTooltip('Delete Bank'), findsNothing);
    expect(find.byIcon(Icons.drag_handle_rounded), findsOneWidget);
    final search = find.byType(TextField);
    await tester.enterText(search, 'missing');
    await tester.pumpAndSettle();
    expect(find.text('No matches'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();

    final cityBank = find.text('City Bank');
    await tester.tap(cityBank);
    await tester.pumpAndSettle();
    expect(find.text('Edit Bank'), findsOneWidget);
    expect(tester.widget<TextField>(nameField).controller!.text, 'City Bank');
    await tester.enterText(nameField, 'Valley Bank');
    await tester.tap(find.widgetWithText(FilledButton, 'Update'));
    await tester.pumpAndSettle();
    expect(cityBank, findsNothing);

    final valleyBank = find.text('Valley Bank');
    await tester.longPress(valleyBank);
    await tester.pumpAndSettle();
    expect(find.text('Delete Bank'), findsOneWidget);
    expect(find.text('Edit Bank'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(valleyBank, findsOneWidget);

    await tester.longPress(valleyBank);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(valleyBank, findsNothing);
    expect(find.text('No banks yet'), findsOneWidget);
    expect(find.text('Bank deleted'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('expense category row gestures preserve color and reordering', (
    tester,
  ) async {
    await _createSampleCategories(db);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    Get.toNamed(AppRoutes.expenseCategories);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FloatingActionButton, 'Add Category'), findsOne);
    expect(find.byTooltip('Edit Category'), findsNothing);
    expect(find.byTooltip('Delete Category'), findsNothing);

    final food = find.widgetWithText(ListTile, 'Food');
    final transport = find.widgetWithText(ListTile, 'Transport');
    final swatch = tester.widget<ListTile>(food).leading! as CircleAvatar;
    final handle = find.descendant(
      of: food,
      matching: find.byIcon(Icons.drag_handle_rounded),
    );
    final drag = await tester.startGesture(tester.getCenter(handle));
    await drag.moveBy(const Offset(0, 24));
    await tester.pump();
    await drag.moveBy(const Offset(0, 22));
    await tester.pumpAndSettle();
    await drag.up();
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(food).dy,
      greaterThan(tester.getTopLeft(transport).dy),
    );

    await tester.tap(food);
    await tester.pumpAndSettle();
    expect(find.text('Edit Expense Category'), findsOneWidget);
    final dialog = find.byType(AlertDialog);
    await tester.enterText(
      find.descendant(of: dialog, matching: find.byType(TextField)),
      'Groceries',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Update'));
    await tester.pumpAndSettle();

    final groceries = find.widgetWithText(ListTile, 'Groceries');
    final updatedSwatch =
        tester.widget<ListTile>(groceries).leading! as CircleAvatar;
    expect(updatedSwatch.backgroundColor, swatch.backgroundColor);
    await tester.longPress(groceries);
    await tester.pumpAndSettle();
    expect(find.text('Delete Category'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(groceries, findsNothing);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    await tester.longPress(transport);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('No expense categories yet'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('dark theme and larger text keep the main pages usable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.takeException(),
      isNull,
      reason: 'Dashboard overflowed in dark theme',
    );
    for (final tab in ['Inc/Exp', 'Accounts', 'Len/Bor', 'More']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: '$tab overflowed in dark theme',
      );
    }
  });

  testWidgets('Account Types uses a floating add button and row gestures', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    Get.toNamed(AppRoutes.accountTypes);
    await tester.pumpAndSettle();

    await tester.tap(
      find.widgetWithText(FloatingActionButton, 'Add Account Type'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Save Account Type'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    final savings = find.widgetWithText(ListTile, 'Savings');
    expect(
      find.descendant(of: savings, matching: find.text('Available / Liquid')),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.drag_handle_rounded), findsWidgets);
    expect(find.byTooltip('Edit Account Type'), findsNothing);
    expect(find.byTooltip('Delete Account Type'), findsNothing);

    await tester.tap(savings);
    await tester.pumpAndSettle();
    expect(find.text('Edit Account Type'), findsOneWidget);
    expect(find.text('Savings'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.longPress(savings);
    await tester.pumpAndSettle();
    expect(find.text('Delete account type?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(savings, findsOneWidget);
  });

  testWidgets('new account type is selected and saved from Add Account', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    Get.to(() => const AccountFormPage());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add account type'));
    await tester.pumpAndSettle();
    expect(find.text('Manage lists'), findsOneWidget);
    await tester.tap(
      find.widgetWithText(FloatingActionButton, 'Add Account Type'),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Provident Fund');
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Investment').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Account Type'));
    await tester.pumpAndSettle();
    expect(find.text('Account Name'), findsOneWidget);
    expect(find.text('Save Account Type'), findsNothing);
    expect(find.text('Provident Fund'), findsOneWidget);
    final type = Get.find<AccountTypeController>().types.firstWhere(
      (t) => t.name == 'Provident Fund',
    );
    await tester.enterText(find.byType(TextFormField).first, 'Retirement');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Save Account'),
      250,
      scrollable: find
          .descendant(
            of: find.byType(AccountFormPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Save Account'));
    await tester.pumpAndSettle();
    final account = (await db.select(db.accounts).get()).single;
    expect(account.accountTypeId, type.id);
  });

  testWidgets('a failed lend save keeps the draft available for retry', (
    tester,
  ) async {
    await db.customStatement("""
      CREATE TRIGGER fail_lend BEFORE INSERT ON lends
      BEGIN SELECT RAISE(ABORT, 'test write failure'); END
    """);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    Get.toNamed(AppRoutes.addLend);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Person'),
      'Test person',
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '25');
    FocusManager.instance.primaryFocus?.unfocus();
    final save = find.widgetWithText(FilledButton, 'Save Lend');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Could not save lend. Please try again.'), findsOneWidget);
    expect(find.text('Test person'), findsOneWidget);
    expect(await db.select(db.lends).get(), isEmpty);
    await db.customStatement('DROP TRIGGER fail_lend');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(save, findsNothing);
    expect((await db.select(db.lends).get()).single.amount, 25);
    expect(find.text('Lend added successfully'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('repayment can add an account and keep its draft', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await Get.find<LendBorrowController>().addEntry(
      personName: 'Jabed',
      amount: 1000,
      type: LendBorrowController.typeLend,
      date: DateTime.now(),
    );
    await tester.tap(find.text('Len/Bor').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Receive'));
    await tester.pumpAndSettle();
    final record = find.widgetWithText(FilledButton, 'Record');
    expect(tester.widget<FilledButton>(record).onPressed, isNull);
    await tester.enterText(find.byType(TextFormField), '300');
    await tester.tap(find.text('Add Account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Test Wallet');
    await tester.tap(find.byType(DropdownButtonFormField<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cash').last);
    await tester.pumpAndSettle();
    tester.testTextInput.hide();
    await tester.scrollUntilVisible(
      find.text('Save Account'),
      250,
      scrollable: find
          .descendant(
            of: find.byType(AccountFormPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Save Account'));
    await tester.pumpAndSettle();
    expect(find.text('Receive repayment'), findsOneWidget);
    expect(find.text('300'), findsOneWidget);
    expect(find.text('Test Wallet'), findsOneWidget);
    await tester.tap(record);
    await tester.pumpAndSettle();
    final calc = await AccountingRepository(db).calculator();
    expect(calc.balanceOf(calc.accounts.single), 30000);

    final entry = find.text('Jabed');
    expect(find.byType(PopupMenuButton<String>), findsNothing);
    await tester.longPress(entry);
    await tester.pumpAndSettle();
    expect(find.text('Delete entry?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(entry, findsOneWidget);

    await tester.longPress(entry);
    await tester.pumpAndSettle();
    expect(find.text('Delete entry?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(entry, findsNothing);
    expect((await db.select(db.lends).get()).single.isDeleted, isTrue);
  });

  testWidgets('partial lend repayment records with the keyboard open', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await AccountingRepository(db).saveAccount(
      institutionName: '',
      name: 'Cash',
      type: 'Cash',
      openingBalance: 0,
      openingBalanceDate: DateTime.now(),
    );
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await Get.find<LendBorrowController>().addEntry(
      personName: 'Jabed',
      amount: 70000,
      type: LendBorrowController.typeLend,
      date: DateTime.now(),
    );
    await tester.tap(find.text('Len/Bor').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Receive').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cash').last);
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      ),
      '20000',
    );
    await tester.pumpAndSettle();
    expect(find.text('Receive repayment'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Record'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect((await db.select(db.lendRepayments).get()).single.amount, 20000);
    expect(
      Get.find<LendBorrowController>().outstandingLends.values.single,
      5000000,
    );
    expect(find.text('Lend • Partial'), findsOneWidget);
  });

  testWidgets('dashboard quick add fab opens new transaction sheet', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    expect(
      find.descendant(of: sheet, matching: find.text('New Transaction')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Add Expense')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Add Income')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Transfer Money')),
      findsOneWidget,
    );

    await tester.tap(
      find.descendant(of: sheet, matching: find.text('Transfer Money')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TransferPage), findsOneWidget);
  });

  testWidgets('income expense search filters and clears results', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _createSampleCategories(db);
    final categories = await ExpenseCategoryRepository(db).getAllCategories();
    final food = categories.firstWhere((c) => c.name == 'Food');
    final transport = categories.firstWhere((c) => c.name == 'Transport');

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final expenseController = Get.find<ExpenseController>();
    await expenseController.addExpense(
      categoryId: food.id,
      amount: 250,
      note: 'Lunch biryani',
      date: DateTime(2026, 4, 2),
    );
    await expenseController.addExpense(
      categoryId: transport.id,
      amount: 80,
      note: 'Bus fare',
      date: DateTime(2026, 4, 1),
    );

    await tester.tap(find.text('Inc/Exp').last);
    await tester.pumpAndSettle();

    expect(find.text('Lunch biryani'), findsOneWidget);
    expect(find.text('Bus fare'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'biryani');
    await tester.pumpAndSettle();

    expect(find.text('Lunch biryani'), findsOneWidget);
    expect(find.text('Bus fare'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();

    expect(find.text('Lunch biryani'), findsOneWidget);
    expect(find.text('Bus fare'), findsOneWidget);
  });

  testWidgets('lend borrow outstanding filter shows empty reset action', (
    tester,
  ) async {
    final accountId = await AccountingRepository(db).saveAccount(
      institutionName: '',
      name: 'Cash',
      type: 'Cash',
      openingBalance: 1000,
      openingBalanceDate: DateTime.now(),
    );

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final lendBorrow = Get.find<LendBorrowController>();
    await lendBorrow.addEntry(
      personName: 'Tariq',
      amount: 500,
      type: LendBorrowController.typeLend,
      accountId: accountId,
      date: DateTime.now(),
    );
    final lend = (await db.select(db.lends).get()).single;
    await lendBorrow.repay(
      id: lend.id,
      type: LendBorrowController.typeLend,
      accountId: accountId,
      amount: 500,
      date: DateTime.now(),
    );

    await tester.tap(find.text('Len/Bor').last);
    await tester.pumpAndSettle();
    expect(find.text('Tariq'), findsOneWidget);

    await tester.tap(find.text('Outstanding only'));
    await tester.pumpAndSettle();
    expect(find.text('No outstanding balances'), findsOneWidget);
    expect(find.text('Show all records'), findsOneWidget);

    await tester.tap(find.text('Show all records'));
    await tester.pumpAndSettle();
    expect(find.text('Tariq'), findsOneWidget);
  });
}
