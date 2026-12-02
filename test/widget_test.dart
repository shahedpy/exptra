import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:drift/native.dart';
import 'package:get/get.dart';

import 'package:exptra/main.dart';
import 'package:exptra/core/db/app_database.dart';
import 'package:exptra/data/repositories/income_repository.dart';
import 'package:exptra/modules/accounts/account_controller.dart';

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

  testWidgets('App boots without dependency errors', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(find.byType(MyApp), findsOneWidget);
  });

  testWidgets('Dashboard sections fit a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const MyApp());
    await tester.runAsync(() => Get.find<AccountController>().reload());
    await tester.pump();

    final summary = find.widgetWithText(Card, 'Net Worth');
    expect(summary, findsOneWidget);
    for (final label in ['This Month', 'Income', 'Expense', 'Net Cash Flow']) {
      expect(
        find.descendant(of: summary, matching: find.text(label)),
        findsOneWidget,
      );
    }
    expect(find.text('Quick Actions'), findsNothing);
    expect(find.text('Recent Activity'), findsOneWidget);
    expect(tester.takeException(), isNull);

    for (final label in ['Income', 'Expense']) {
      final metric = find.descendant(of: summary, matching: find.text(label));
      await tester.ensureVisible(metric);
      await tester.tap(metric);
      await tester.pumpAndSettle();

      final filter = find.widgetWithText(ChoiceChip, label);
      expect(tester.widget<ChoiceChip>(filter).selected, isTrue);
      expect(find.text('This month'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'Dashboard shows the latest six entries without an expand button',
    (tester) async {
      final income = IncomeRepository(db);
      final now = DateTime.now();
      for (var daysAgo = 0; daysAgo < 7; daysAgo++) {
        await income.insertIncome(
          amount: 100,
          date: now.subtract(Duration(days: daysAgo)),
          note: 'Income entry $daysAgo',
        );
      }

      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();

      expect(find.text('See all'), findsNothing);
      for (var daysAgo = 0; daysAgo < 6; daysAgo++) {
        expect(find.text('Income entry $daysAgo'), findsOneWidget);
      }
      expect(find.text('Income entry 6'), findsNothing);
    },
  );
}
