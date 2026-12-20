// تست‌های لبه مهاجرت v2→v3 — تسک T13
//
// ۱) ضریب تبدیل ۱ (کاربر اعلام کرده داده‌ها ریال بوده) — بدون ×۱۰
// ۲) بازگشایی دیتابیس مهاجرت‌شده — مهاجرت دوباره اجرا نمی‌شود (idempotent)
// ۳) TrialBalance به‌صورت مستقیم — سند ناتوازن = استثنا
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:hesabinoo/db/app_db.dart';
import 'package:hesabinoo/db/migrations/migration_utils.dart';
import 'package:hesabinoo/db/migrations/trial_balance.dart';

/// ساخت مینیمال دیتابیس v2 روی فایل — یک کالا، یک مشتری، یک فاکتور
void createMinimalLegacyDb(String path, {required int invoiceTotal}) {
  final sqlite = sqlite3.open(path);
  sqlite.execute('''
    CREATE TABLE products (
      id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
      sku TEXT NOT NULL DEFAULT '', variant TEXT NOT NULL DEFAULT '',
      category TEXT NOT NULL DEFAULT 'عمومی',
      buy_price INTEGER NOT NULL DEFAULT 0, sell_price INTEGER NOT NULL DEFAULT 0,
      stock INTEGER NOT NULL DEFAULT 0, min_stock INTEGER NOT NULL DEFAULT 3,
      image_path TEXT NOT NULL DEFAULT '', created_at INTEGER NOT NULL
    )
  ''');
  sqlite.execute('''
    CREATE TABLE customers (
      id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
      phone TEXT NOT NULL DEFAULT '', note TEXT NOT NULL DEFAULT '',
      debt INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL
    )
  ''');
  sqlite.execute('''
    CREATE TABLE invoices (
      id INTEGER PRIMARY KEY AUTOINCREMENT, invoice_number TEXT NOT NULL,
      customer_id INTEGER, customer_name TEXT NOT NULL,
      subtotal INTEGER NOT NULL DEFAULT 0, discount INTEGER NOT NULL DEFAULT 0,
      shipping_cost INTEGER NOT NULL DEFAULT 0, total INTEGER NOT NULL DEFAULT 0,
      total_profit INTEGER NOT NULL DEFAULT 0,
      payment_method TEXT NOT NULL DEFAULT 'pos',
      paid_amount INTEGER NOT NULL DEFAULT 0,
      shipping_status TEXT NOT NULL DEFAULT 'none',
      tracking_code TEXT NOT NULL DEFAULT '', note TEXT NOT NULL DEFAULT '',
      created_at INTEGER NOT NULL
    )
  ''');
  sqlite.execute('''
    CREATE TABLE invoice_items (
      id INTEGER PRIMARY KEY AUTOINCREMENT, invoice_id INTEGER NOT NULL,
      product_id INTEGER NOT NULL, product_name TEXT NOT NULL,
      variant TEXT NOT NULL DEFAULT '', quantity INTEGER NOT NULL DEFAULT 1,
      unit_buy_price INTEGER NOT NULL DEFAULT 0, unit_sell_price INTEGER NOT NULL DEFAULT 0
    )
  ''');
  sqlite.execute('''
    CREATE TABLE expenses (
      id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL,
      category TEXT NOT NULL DEFAULT 'other', amount INTEGER NOT NULL DEFAULT 0,
      note TEXT NOT NULL DEFAULT '', created_at INTEGER NOT NULL
    )
  ''');

  final now = DateTime(2025, 9, 10, 9, 0).millisecondsSinceEpoch;
  sqlite.execute(
    "INSERT INTO products (name, sku, category, buy_price, sell_price, stock, min_stock, created_at) "
    "VALUES ('کیف چرم', 'BAG-1', 'عمومی', 300000, 500000, 5, 2, $now)",
  );
  sqlite.execute(
    "INSERT INTO customers (name, debt, created_at) VALUES ('حسن کاظمی', 0, $now)",
  );
  sqlite.execute(
    "INSERT INTO invoices (invoice_number, customer_id, customer_name, subtotal, total, "
    "total_profit, payment_method, paid_amount, created_at) "
    "VALUES ('2001', 1, 'حسن کاظمی', $invoiceTotal, $invoiceTotal, 0, 'cash', $invoiceTotal, $now)",
  );
  sqlite.execute(
    "INSERT INTO invoice_items (invoice_id, product_id, product_name, quantity, "
    "unit_buy_price, unit_sell_price) VALUES (1, 1, 'کیف چرم', 1, 300000, 500000)",
  );
  sqlite.execute('PRAGMA user_version = 2');
  sqlite.dispose();
}

void main() {
  test('مهاجرت با ضریب ۱ (داده ریال) — مبالغ بدون تبدیل منتقل می‌شوند',
      () async {
    final tempDir =
        await Directory.systemTemp.createTemp('hesabinoo_mig_f1_');
    final dbPath = '${tempDir.path}${Platform.pathSeparator}db_f1.db';
    createMinimalLegacyDb(dbPath, invoiceTotal: 500000);

    final db = AppDb.forTesting(
      NativeDatabase.file(dbPath),
      seedOnCreate: false,
      migrationCurrencyFactor: 1, // کاربر اعلام کرده: داده ریال بوده
    );
    addTearDown(() async {
      await db.close();
      await tempDir.delete(recursive: true);
    });

    await db.customSelect('SELECT 1').get(); // مهاجرت اجرا می‌شود

    final doc = await db.customSelect(
      "SELECT total FROM documents WHERE doc_type = 'sales_invoice'",
    ).getSingle();
    expect((doc.data['total'] ?? 0) as int, 500000,
        reason: 'با ضریب ۱ هیچ تبدیلی نباید رخ دهد');

    final factor = await db.customSelect(
      "SELECT value FROM app_meta WHERE key = 'currency_conv_factor'",
    ).getSingle();
    expect(factor.data['value'], '1');
  });

  test('بازگشایی دیتابیس مهاجرت‌شده، داده را دوباره تکرار نمی‌کند',
      () async {
    final tempDir =
        await Directory.systemTemp.createTemp('hesabinoo_mig_reopen_');
    final dbPath = '${tempDir.path}${Platform.pathSeparator}db_reopen.db';
    createMinimalLegacyDb(dbPath, invoiceTotal: 500000);

    final db = AppDb.forTesting(NativeDatabase.file(dbPath));
    await db.customSelect('SELECT 1').get();
    await db.close();

    // بازگشایی دوم — user_version=3 است؛ onUpgrade دیگر اجرا نمی‌شود
    final db2 = AppDb.forTesting(NativeDatabase.file(dbPath));
    addTearDown(() async {
      await db2.close();
      await tempDir.delete(recursive: true);
    });
    await db2.customSelect('SELECT 1').get();

    final docs = await db2.customSelect(
      "SELECT COUNT(*) AS c FROM documents WHERE doc_type = 'sales_invoice'",
    ).getSingle();
    expect((docs.data['c'] ?? 0) as int, 1,
        reason: 'مهاجرت فقط یک‌بار باید اجرا شده باشد');
  });

  group('TrialBalance', () {
    late AppDb db;
    late int fyId;
    late int cashId;

    setUp(() async {
      db = AppDb.forTesting(NativeDatabase.memory(), seedOnCreate: true);
      await db.customSelect('SELECT 1').get();
      final fy = await db
          .customSelect("SELECT id FROM fiscal_years WHERE status='open'")
          .getSingle();
      fyId = fy.data['id'] as int;
      final cash = await db
          .customSelect("SELECT id FROM cash_accounts LIMIT 1")
          .getSingle();
      cashId = cash.data['id'] as int;
    });

    tearDown(() async {
      await db.close();
    });

    test('دفاتر خالی متوازن است', () async {
      final report = await TrialBalance.checkAll(db);
      expect(report.isBalanced, isTrue);
      expect(report.entryCount, 0);
    });

    test('سند متوازن پذیرفته می‌شود', () async {
      final acc = await db.customSelect(
        "SELECT id FROM accounts WHERE code = '110101'",
      ).getSingle();
      final creditAcc = await db.customSelect(
        "SELECT id FROM accounts WHERE code = '410101'",
      ).getSingle();
      final entryId = await db.into(db.journalEntries).insert(
            JournalEntriesCompanion.insert(
              voucherNo: 1,
              fiscalYearId: fyId,
              dateG: '2025-01-01',
              dateJ: '1404/01/01',
              kind: 'manual',
              status: const Value('final'),
              isBalanced: const Value(true),
              totalDebit: const Value(1000),
              totalCredit: const Value(1000),
            ),
          );
      await db.into(db.journalLines).insert(
            JournalLinesCompanion.insert(
              entryId: entryId,
              lineNo: 1,
              accountId: acc.data['id'] as int,
              debit: const Value(1000),
            ),
          );
      await db.into(db.journalLines).insert(
            JournalLinesCompanion.insert(
              entryId: entryId,
              lineNo: 2,
              accountId: creditAcc.data['id'] as int,
              credit: const Value(1000),
            ),
          );
      final report = await TrialBalance.checkAll(db);
      expect(report.entryCount, 1);
      expect(report.totalDebit, 1000);
      expect(report.isBalanced, isTrue);
    });

    test('سند ناتوازن استثنا می‌دهد', () async {
      final acc = await db.customSelect(
        "SELECT id FROM accounts WHERE code = '110101'",
      ).getSingle();
      final creditAcc = await db.customSelect(
        "SELECT id FROM accounts WHERE code = '410101'",
      ).getSingle();
      final entryId = await db.into(db.journalEntries).insert(
            JournalEntriesCompanion.insert(
              voucherNo: 1,
              fiscalYearId: fyId,
              dateG: '2025-01-01',
              dateJ: '1404/01/01',
              kind: 'manual',
              status: const Value('final'),
              totalDebit: const Value(1000),
              totalCredit: const Value(900),
            ),
          );
      await db.into(db.journalLines).insert(
            JournalLinesCompanion.insert(
              entryId: entryId,
              lineNo: 1,
              accountId: acc.data['id'] as int,
              debit: const Value(1000),
            ),
          );
      await db.into(db.journalLines).insert(
            JournalLinesCompanion.insert(
              entryId: entryId,
              lineNo: 2,
              accountId: creditAcc.data['id'] as int,
              credit: const Value(900),
            ),
          );

      await expectLater(
        TrialBalance.checkAll(db),
        throwsA(isA<TrialBalanceException>()),
      );
    });

    test('MigrationDates epoch → تاریخ دوگانه', () {
      // ۱۵ مرداد ۱۴۰۴ ساعت ۱۰:۳۰ به‌وقت ایران (UTC+3:30)
      final g = DateTime(2025, 8, 6, 10, 30); // میلادی معادل
      final (dateG, dateJ) =
          MigrationDates.fromDateTime(g);
      expect(dateG, '2025-08-06');
      expect(dateJ, '1404/05/15');
      final fromEpoch =
          MigrationDates.fromEpochMs(g.millisecondsSinceEpoch);
      expect(fromEpoch.$2, '1404/05/15');
    });
  });
}
