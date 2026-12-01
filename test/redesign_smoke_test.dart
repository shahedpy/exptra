import 'package:drift/native.dart';
import 'package:exptra/core/db/app_database.dart';
import 'package:exptra/core/routes/app_routes.dart';
import 'package:exptra/main.dart';
import 'package:exptra/modules/accounts/account_form_page.dart';
import 'package:exptra/modules/accounts/transfer_page.dart';
import 'package:exptra/modules/account_type/account_type_controller.dart';
import 'package:exptra/modules/reports/report_page.dart';
import 'package:exptra/modules/lend_borrow/lend_borrow_controller.dart';
import 'package:exptra/data/repositories/accounting_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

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

    for (final label in [
      'Reports',
      'Expense Categories',
      'Income Sources',
      'Banks',
      'Account Types',
    ]) {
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

  testWidgets('new dropdown values are available after returning to forms', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    for (final (formRoute, manageLabel, addButton, newName) in [
      (
        AppRoutes.addIncome,
        'Add income source',
        find.widgetWithText(FloatingActionButton, 'Add Income Source'),
        'Project Bonus',
      ),
      (
        AppRoutes.addExpense,
        'Add expense category',
        find.text('Add Category'),
        'Home Repairs',
      ),
    ]) {
      Get.toNamed(formRoute);
      await tester.pumpAndSettle();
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
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      expect(find.text(newName), findsWidgets);
      Get.back();
      await tester.pumpAndSettle();
      Get.back();
      await tester.pumpAndSettle();
    }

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
    await tester.tap(find.widgetWithText(ElevatedButton, 'Update'));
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
    await tester.tap(find.text('Select account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test Wallet'));
    await tester.pumpAndSettle();
    await tester.tap(record);
    await tester.pumpAndSettle();
    final calc = await AccountingRepository(db).calculator();
    expect(calc.balanceOf(calc.accounts.single), 30000);

    await tester.tap(find.byTooltip('Entry options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete entry?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Jabed'), findsNothing);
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
}
