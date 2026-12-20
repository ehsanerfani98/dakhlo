// تست هم‌ارزی مهاجرت داده v2→v3 — تسک T13
//
// سناریو: یک دیتابیس واقعی نسخه ۲ (همان Schema و رفتار AppDatabase فعلی)
// با «داده نمونه» ساخته می‌شود؛ سپس AppDb روی همان فایل باز می‌شود تا
// مسیر واقعی onUpgrade (تغییرنام + createAll + Seed + مهاجرت اتمی +
// تراز آزمایشی) اجرا شود؛ در پایان هم‌ارزی خروجی قدیم و جدید کنترل
// می‌شود (فاز M3 — «خروجی قدیم == جدید روی همان داده»).
//
// داده نمونه: پوشاک + لوازم یدکی (پروفایل کارفرما)، ۳ فاکتور فروش با
// سه روش پرداخت (pos/نسیه/نقدی جزئی)، یک خرید از تأمین‌کننده، یک برگشتی
// فروش متصل به فاکتور و دو هزینه.
import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:hesabinoo/db/app_db.dart';

void main() {
  late Directory tempDir;
  late String dbPath;
  late AppDb db;

  // مبالغ نمونه به تومان (داده قدیمی) — انتظار: همه ×۱۰ در سیستم جدید
  const p1Buy = 200000, p1Sell = 350000, p1Stock = 9; // تیشرت مردانه
  const p2Buy = 450000, p2Sell = 700000, p2Stock = 4; // شلوار جین (با تنوع)
  const p3Buy = 800000, p3Sell = 1200000, p3Stock = 2; // لنت ترمز

  const inv1Total = 730000, inv1Paid = 730000; // pos — کامل نقدی
  const inv2Total = 650000, inv2Paid = 0; // نسیه کامل
  const inv3Total = 1200000, inv3Paid = 600000; // نقدی جزئی
  const cust1Debt = 500000;
  const purchaseTotal = 1600000;
  const refundTotal = 350000;
  const exp1 = 500000, exp2 = 100000;

  /// ساختن دیتابیس v2 روی فایل — دقیقاً همان Schema فعلی اپ
  void createLegacyDb(String path) {
    final sqlite = sqlite3.open(path);
    sqlite.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        sku TEXT NOT NULL DEFAULT '',
        variant TEXT NOT NULL DEFAULT '',
        category TEXT NOT NULL DEFAULT 'عمومی',
        buy_price INTEGER NOT NULL DEFAULT 0,
        sell_price INTEGER NOT NULL DEFAULT 0,
        stock INTEGER NOT NULL DEFAULT 0,
        min_stock INTEGER NOT NULL DEFAULT 3,
        image_path TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL
      )
    ''');
    sqlite.execute('''
      CREATE TABLE customers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        debt INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');
    sqlite.execute('''
      CREATE TABLE invoices (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_number TEXT NOT NULL,
        customer_id INTEGER,
        customer_name TEXT NOT NULL,
        subtotal INTEGER NOT NULL DEFAULT 0,
        discount INTEGER NOT NULL DEFAULT 0,
        shipping_cost INTEGER NOT NULL DEFAULT 0,
        total INTEGER NOT NULL DEFAULT 0,
        total_profit INTEGER NOT NULL DEFAULT 0,
        payment_method TEXT NOT NULL DEFAULT 'pos',
        paid_amount INTEGER NOT NULL DEFAULT 0,
        shipping_status TEXT NOT NULL DEFAULT 'none',
        tracking_code TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL
      )
    ''');
    sqlite.execute('''
      CREATE TABLE invoice_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        product_name TEXT NOT NULL,
        variant TEXT NOT NULL DEFAULT '',
        quantity INTEGER NOT NULL DEFAULT 1,
        unit_buy_price INTEGER NOT NULL DEFAULT 0,
        unit_sell_price INTEGER NOT NULL DEFAULT 0
      )
    ''');
    sqlite.execute('''
      CREATE TABLE expenses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'other',
        amount INTEGER NOT NULL DEFAULT 0,
        note TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL
      )
    ''');
    sqlite.execute('''
      CREATE TABLE purchases (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        supplier_name TEXT NOT NULL DEFAULT '',
        total INTEGER NOT NULL DEFAULT 0,
        note TEXT NOT NULL DEFAULT '',
        date INTEGER NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    sqlite.execute('''
      CREATE TABLE purchase_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        purchase_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        product_name TEXT NOT NULL,
        variant TEXT NOT NULL DEFAULT '',
        quantity INTEGER NOT NULL DEFAULT 1,
        unit_cost INTEGER NOT NULL DEFAULT 0
      )
    ''');
    sqlite.execute('''
      CREATE TABLE sales_returns (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_id INTEGER NOT NULL,
        invoice_number TEXT NOT NULL DEFAULT '',
        customer_id INTEGER,
        customer_name TEXT NOT NULL DEFAULT '',
        refund_total INTEGER NOT NULL DEFAULT 0,
        reason TEXT NOT NULL DEFAULT '',
        date INTEGER NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    sqlite.execute('''
      CREATE TABLE sales_return_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        return_id INTEGER NOT NULL,
        invoice_item_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        product_name TEXT NOT NULL,
        variant TEXT NOT NULL DEFAULT '',
        quantity INTEGER NOT NULL DEFAULT 1,
        unit_sell_price INTEGER NOT NULL DEFAULT 0
      )
    ''');

    final now = DateTime(2025, 8, 15, 10, 30)
        .millisecondsSinceEpoch; // داخل سال مالی جاری
    final earlier = DateTime(2025, 7, 1, 12, 0).millisecondsSinceEpoch;

    // کالاها — موجودی ستون stock = وضعیت «فعلی» (بعد از همه گردش‌ها)
    sqlite.execute(
      "INSERT INTO products (name, sku, variant, category, buy_price, sell_price, stock, min_stock, image_path, created_at) VALUES "
      "('تیشرت مردانه', 'TSH-001', '', 'پوشاک', $p1Buy, $p1Sell, $p1Stock, 3, '', $earlier), "
      "('شلوار جین', 'JN-001', 'آبی-۳۲', 'پوشاک', $p2Buy, $p2Sell, $p2Stock, 2, '/img/jeans.png', $earlier), "
      "('لنت ترمز پراید', 'BRK-101', '', 'لوازم یدکی', $p3Buy, $p3Sell, $p3Stock, 1, '', $earlier)",
    );

    // مشتری‌ها — مشتری ۱ بدهکار
    sqlite.execute(
      "INSERT INTO customers (name, phone, note, debt, created_at) VALUES "
      "('علی رضایی', '09121234567', 'مشتری دائم', $cust1Debt, $earlier), "
      "('مریم احمدی', '09351112233', '', 0, $earlier)",
    );

    // فاکتورهای فروش
    sqlite.execute(
      "INSERT INTO invoices (invoice_number, customer_id, customer_name, subtotal, discount, shipping_cost, total, total_profit, payment_method, paid_amount, shipping_status, tracking_code, note, created_at) VALUES "
      "('1001', 1, 'علی رضایی', 700000, 0, 30000, $inv1Total, 300000, 'pos', $inv1Paid, 'delivered', 'TRK-111', 'ارسال با پست', $now), "
      "('1002', 2, 'مریم احمدی', 700000, 50000, 0, $inv2Total, 250000, 'credit', $inv2Paid, 'none', '', '', $now), "
      "('1003', 1, 'علی رضایی', 1200000, 0, 0, $inv3Total, 400000, 'cash', $inv3Paid, 'none', '', '', $now)",
    );
    // ردیف‌ها: inv1: 2×تیشرت | inv2: 1×شلوار | inv3: 1×لنت
    sqlite.execute(
      "INSERT INTO invoice_items (invoice_id, product_id, product_name, variant, quantity, unit_buy_price, unit_sell_price) VALUES "
      "(1, 1, 'تیشرت مردانه', '', 2, $p1Buy, $p1Sell), "
      "(2, 2, 'شلوار جین', 'آبی-۳۲', 1, $p2Buy, $p2Sell), "
      "(3, 3, 'لنت ترمز پراید', '', 1, $p3Buy, $p3Sell)",
    );

    // خرید از تأمین‌کننده
    sqlite.execute(
      "INSERT INTO purchases (supplier_name, total, note, date, created_at) VALUES "
      "('فروشگاه لوازم یدکی مرکزی', $purchaseTotal, 'خرید عمده', $earlier, $earlier)",
    );
    sqlite.execute(
      "INSERT INTO purchase_items (purchase_id, product_id, product_name, variant, quantity, unit_cost) VALUES "
      "(1, 3, 'لنت ترمز پراید', '', 2, $p3Buy)",
    );

    // برگشتی فروش متصل به فاکتور ۱
    sqlite.execute(
      "INSERT INTO sales_returns (invoice_id, invoice_number, customer_id, customer_name, refund_total, reason, date, created_at) VALUES "
      "(1, '1001', 1, 'علی رضایی', $refundTotal, 'سایز نامناسب', $now, $now)",
    );
    sqlite.execute(
      "INSERT INTO sales_return_items (return_id, invoice_item_id, product_id, product_name, variant, quantity, unit_sell_price) VALUES "
      "(1, 1, 1, 'تیشرت مردانه', '', 1, $p1Sell)",
    );

    // هزینه‌ها
    sqlite.execute(
      "INSERT INTO expenses (title, category, amount, note, created_at) VALUES "
      "('اجاره مغازه', 'rent', $exp1, 'ماه مرداد', $now), "
      "('هزینه ارسال سفارش', 'shipping', $exp2, '', $now)",
    );

    sqlite.execute('PRAGMA user_version = 2');
    sqlite.dispose();
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('hesabinoo_mig_');
    dbPath = '${tempDir.path}${Platform.pathSeparator}dakhlo_v1.db';
    createLegacyDb(dbPath);
    db = AppDb.forTesting(NativeDatabase(File(dbPath)), seedOnCreate: false);
    // باز کردن واقعی اتصال → درفت user_version=2 را می‌بیند و مهاجرت
    // کامل (تغییرنام + createAll + Seed + تبدیل اتمی + تراز آزمایشی) اجرا می‌شود
    await db.customSelect('SELECT 1').get();
  });

  tearDown(() async {
    await db.close();
    await tempDir.delete(recursive: true);
  });

  group('ساختار پس از مهاجرت', () {
    test('جدول‌های قدیمی دست‌نخورده باقی مانده‌اند و products به legacy_products '
        'تغییرنام یافته است', () async {
      final legacyInv = await db
          .customSelect('SELECT COUNT(*) AS c FROM invoices')
          .getSingle();
      expect((legacyInv.data['c'] ?? 0) as int, 3);

      final legacyProducts = await db
          .customSelect('SELECT COUNT(*) AS c FROM legacy_products')
          .getSingle();
      expect((legacyProducts.data['c'] ?? 0) as int, 3);

      // products جدید با ساختار v3 (ستون name_fa)
      final v3Products = await db
          .customSelect('SELECT COUNT(*) AS c FROM products WHERE name_fa IS NOT NULL')
          .getSingle();
      expect((v3Products.data['c'] ?? 0) as int, 3);
    });

    test('user_version به ۳ ارتقا یافته است', () async {
      final v = await db.customSelect('PRAGMA user_version').getSingle();
      expect((v.data['user_version'] ?? 0) as int, 3);
    });

    test('Snapshot ایمنی M0 کنار فایل دیتابیس ساخته شده است', () {
      final backupDir =
          Directory('${tempDir.path}${Platform.pathSeparator}backup');
      expect(backupDir.existsSync(), isTrue);
      final snapshots = backupDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.db') && !f.path.endsWith('-wal') && !f.path.endsWith('-shm'))
          .toList();
      expect(snapshots, isNotEmpty,
          reason: 'حداقل یک Snapshot pre_migration_v3 باید وجود داشته باشد');
    });

    test('فلگ‌های مهاجرت در app_meta ثبت شده‌اند', () async {
      final rows = await db.customSelect(
        "SELECT key, value FROM app_meta WHERE key IN "
        "('migrated_v2_to_v3', 'currency_conv_done', 'currency_conv_factor', "
        "'migration_pending_confirm', 'seed_v3_done')",
      ).get();
      final meta = {for (final r in rows) r.data['key'] as String: r.data['value']};
      expect(meta['migrated_v2_to_v3'], '1');
      expect(meta['currency_conv_done'], '1');
      expect(meta['currency_conv_factor'], '10');
      expect(meta['migration_pending_confirm'], '1');
      expect(meta['seed_v3_done'], '1',
          reason: 'Seed باید در جریان مهاجرت نیز اجرا شده باشد');
    });
  });

  group('هم‌ارزی کالا و انبار', () {
    test('کالاها با قیمت ×۱۰ و دسته و واحد منتقل شده‌اند', () async {
      final rows =
          await db.customSelect('SELECT * FROM products ORDER BY name_fa').get();
      expect(rows, hasLength(3));
      final byName = {
        for (final r in rows) r.data['name_fa'] as String: r.data,
      };
      final tshirt = byName['تیشرت مردانه']!;
      expect((tshirt['default_buy_price'] ?? 0) as int, p1Buy * 10);
      expect((tshirt['default_sell_price'] ?? 0) as int, p1Sell * 10);
      expect(tshirt['code'], 'TSH-001');

      // تنوع شلوار
      final variants = await db.customSelect('SELECT * FROM variants').get();
      expect(variants, hasLength(1));
      expect(variants.first.data['attributes_json'],
          contains('آبی-۳۲'));

      // دسته‌ها و واحدها
      final cats = await db.customSelect('SELECT * FROM categories').get();
      expect(cats.map((c) => c.data['name_fa']),
          containsAll(<String>['پوشاک', 'لوازم یدکی']));
      final units = await db.customSelect('SELECT * FROM product_units').get();
      expect(units, hasLength(3));
    });

    test('موجودی جدید دقیقا برابر موجودی ثبت‌شده نسخه ۲ است و کاردکس '
        'متوازن است', () async {
      final levels = await db.customSelect(
        'SELECT product_id, qty_base, avg_cost FROM stock_levels ORDER BY product_id',
      ).get();
      expect(levels.map((l) => (l.data['qty_base'] as num).toDouble())
          .toList(), hasLength(3));

      // موجودی هر کالا == مقدار قدیمی
      final prodRows = await db
          .customSelect(
            'SELECT p.id, p.name_fa, s.qty_base FROM products p '
            'JOIN stock_levels s ON s.product_id = p.id ORDER BY p.name_fa',
          )
          .get();
      final qtyByName = {
        for (final r in prodRows)
          r.data['name_fa'] as String: (r.data['qty_base'] as num).toDouble(),
      };
      expect(qtyByName['تیشرت مردانه'], p1Stock.toDouble());
      expect(qtyByName['شلوار جین'], p2Stock.toDouble());
      expect(qtyByName['لنت ترمز پراید'], p3Stock.toDouble());

      // کاردکس: جمع علامت‌دار حرکات == موجودی (متوازن بودن سند تعدیل)
      final moves = await db.customSelect(
        'SELECT m.product_id, SUM(m.qty_base) AS net, p.name_fa '
        'FROM stock_moves m JOIN products p ON p.id = m.product_id '
        'GROUP BY m.product_id',
      ).get();
      for (final m in moves) {
        final name = m.data['name_fa'] as String;
        expect((m.data['net'] as num).toDouble(), qtyByName[name],
            reason: 'جمع کاردکس $name باید با موجودی برابر باشد');
      }
    });

    test('سند تعدیل مهاجرت ساخته شده است (اختلاف گردش تاریخی)', () async {
      // گردش تاریخی نمونه: تیشرت −۲ فروش +۱ برگشت = −۱ ولی موجودی ۹ است
      // → باید سند تعدیل وجود داشته باشد
      final adj = await db.customSelect(
        "SELECT COUNT(*) AS c FROM documents WHERE doc_type IN "
        "('adjustment_in', 'adjustment_out')",
      ).getSingle();
      expect((adj.data['c'] ?? 0) as int, greaterThan(0));
    });

    test('لایه بهایی با بهای خرید ×۱۰ ساخته شده است', () async {
      final layers = await db.customSelect(
        'SELECT cl.qty, cl.unit_cost, p.name_fa FROM cost_layers cl '
        'JOIN products p ON p.id = cl.product_id',
      ).get();
      final byName = {
        for (final l in layers) l.data['name_fa'] as String: l.data,
      };
      expect((byName['تیشرت مردانه']!['unit_cost'] ?? 0) as int, p1Buy * 10);
    });
  });

  group('هم‌ارزی طرف حساب‌ها', () {
    test('مشتریان و تأمین‌کننده به parties منتقل شده‌اند + تفصیلی‌ها', () async {
      final parties =
          await db.customSelect('SELECT * FROM parties ORDER BY full_name').get();
      // ۲ مشتری + ۱ تأمین‌کننده خودکار
      expect(parties, hasLength(3));
      final names =
          parties.map((p) => p.data['full_name'] as String).toSet();
      expect(names, containsAll(<String>['علی رضایی', 'مریم احمدی',
          'فروشگاه لوازم یدکی مرکزی']));

      // سرفصل‌های تفصیلی ساخته‌شده از طرف حساب‌ها (کد ۹۱…)
      final tafsili = await db.customSelect(
        "SELECT COUNT(*) AS c FROM accounts WHERE kind = 'tafsili'",
      ).getSingle();
      expect((tafsili.data['c'] ?? 0) as int, 3);

      // رابط تفصیلی با حساب دریافتنی/پرداختنی
      final rels = await db.customSelect(
        "SELECT COUNT(*) AS c FROM account_relations ar "
        "JOIN accounts a ON a.id = ar.account_id WHERE a.code IN ('110201', '210101')",
      ).getSingle();
      expect((rels.data['c'] ?? 0) as int, 3);
    });
  });

  group('هم‌ارزی اسناد تجاری و خزانه', () {
    test('فاکتورهای فروش با مبالغ ×۱۰ و شماره قدیمی در یادداشت', () async {
      final rows = await db.customSelect(
        "SELECT * FROM documents WHERE doc_type = 'sales_invoice' ORDER BY doc_no",
      ).get();
      expect(rows, hasLength(3));
      final totals = rows
          .map((r) => (r.data['total'] ?? 0) as int)
          .toList()
        ..sort();
      expect(totals, [inv2Total * 10, inv1Total * 10, inv3Total * 10]);
      // همه قطعی
      for (final r in rows) {
        expect(r.data['status'], 'confirmed');
      }
      // شماره قدیمی حفظ شده
      final notes = rows.map((r) => r.data['note'] as String).join(' ');
      expect(notes, contains('1001'));
      expect(notes, contains('1002'));
      expect(notes, contains('1003'));
    });

    test('سند خرید و برگشتی متصل به فاکتور', () async {
      final purchase = await db.customSelect(
        "SELECT * FROM documents WHERE doc_type = 'purchase_invoice'",
      ).getSingle();
      expect((purchase.data['total'] ?? 0) as int, purchaseTotal * 10);
      expect(purchase.data['party_name_snapshot'], 'فروشگاه لوازم یدکی مرکزی');

      final ret = await db.customSelect(
        "SELECT * FROM documents WHERE doc_type = 'sales_return'",
      ).getSingle();
      expect((ret.data['total'] ?? 0) as int, refundTotal * 10);
      expect(ret.data['ref_doc_id'], isNotNull,
          reason: 'برگشتی باید به فاکتور مبدا متصل باشد');
    });

    test('ردیف‌های اسناد با قیمت واحد ×۱۰', () async {
      final lines = await db.customSelect(
        'SELECT * FROM doc_lines WHERE unit_price > 0 ORDER BY id',
      ).get();
      expect(lines, isNotEmpty);
      // ردیف فاکتور ۱: ۲×۳۵۰۰۰۰۰ = ۷٬۰۰۰٬۰۰۰ ریال
      final inv1Lines = await db.customSelect(
        "SELECT dl.* FROM doc_lines dl JOIN documents d ON d.id = dl.doc_id "
        "WHERE d.doc_type = 'sales_invoice' AND dl.line_no = 1 AND d.note LIKE '%1001%'",
      ).getSingle();
      expect((inv1Lines.data['line_total'] ?? 0) as int, 700000 * 10);
    });

    test('پرداخت‌های فاکتور و هزینه‌ها در خزانه با ×۱۰', () async {
      final receipts = await db.customSelect(
        "SELECT COALESCE(SUM(amount), 0) AS s FROM payments WHERE kind = 'receipt'",
      ).getSingle();
      expect((receipts.data['s'] ?? 0) as int, (inv1Paid + inv3Paid) * 10);

      final expensePays = await db.customSelect(
        "SELECT COALESCE(SUM(amount), 0) AS s FROM payments WHERE kind = 'payment'",
      ).getSingle();
      expect((expensePays.data['s'] ?? 0) as int, (exp1 + exp2) * 10);

      // اتصال پرداخت به سند
      final links = await db
          .customSelect('SELECT COUNT(*) AS c FROM doc_payments')
          .getSingle();
      expect((links.data['c'] ?? 0) as int, 2,
          reason: 'فاکتور pos و نقدی جزئی هرکدام یک پرداخت دارند');
    });
  });

  group('هم‌ارزی حسابداری', () {
    test('سند افتتاحیه: موجودی + مطالبات مشتری + سرمایه', () async {
      final opening = await db.customSelect(
        "SELECT * FROM journal_entries WHERE kind = 'auto_opening'",
      ).getSingle();
      final total = (opening.data['total_debit'] ?? 0) as int;

      // موجودی: (۹×۲۰۰۰۰۰ + ۴×۴۵۰۰۰۰ + ۲×۸۰۰۰۰۰)×۱۰ = ۵۲٬۰۰۰٬۰۰۰ ریال
      final inventory = (p1Stock * p1Buy + p2Stock * p2Buy + p3Stock * p3Buy) * 10;
      // مطالبات: ۵۰۰۰۰۰×۱۰
      final receivable = cust1Debt * 10;
      expect(total, inventory + receivable);

      final lines = await db.customSelect(
        'SELECT jl.debit, jl.credit, a.code FROM journal_lines jl '
        'JOIN accounts a ON a.id = jl.account_id '
        'WHERE jl.entry_id = ${opening.data['id']}',
      ).get();
      final byCode = {for (final l in lines) l.data['code'] as String: l.data};
      expect((byCode['110401']!['debit'] ?? 0) as int, inventory);
      expect((byCode['110201']!['debit'] ?? 0) as int, receivable);
      expect((byCode['310101']!['credit'] ?? 0) as int, inventory + receivable);

      // تفصیلی مشتری بدهکار روی ردیف دریافتنی
      final tafsiliLines = await db.customSelect(
        "SELECT COUNT(*) AS c FROM journal_lines WHERE entry_id = "
        "${opening.data['id']} AND account_id = (SELECT id FROM accounts WHERE code = '110201') "
        'AND tafsili_id IS NOT NULL',
      ).getSingle();
      expect((tafsiliLines.data['c'] ?? 0) as int, 1);
    });

    test('هر سند متوازن است و تراز آزمایشی کل برقرار است', () async {
      final report =
          await db.customSelect(
        'SELECT COUNT(*) AS c FROM journal_entries WHERE total_debit <> total_credit '
        'OR total_debit <> (SELECT COALESCE(SUM(debit),0) FROM journal_lines WHERE entry_id = journal_entries.id)',
      ).getSingle();
      expect((report.data['c'] ?? 0) as int, 0,
          reason: 'هیچ سندی نباید ناتوازن باشد');

      final global = await db.customSelect(
        'SELECT COALESCE(SUM(debit),0) AS d, COALESCE(SUM(credit),0) AS c '
        'FROM journal_lines',
      ).getSingle();
      expect(global.data['d'], global.data['c']);

      // فروش ×۱۰ == اعتبار حساب فروش
      final sales = await db.customSelect(
        "SELECT COALESCE(SUM(credit), 0) AS s FROM journal_lines "
        "WHERE account_id = (SELECT id FROM accounts WHERE code = '410101')",
      ).getSingle();
      expect((sales.data['s'] ?? 0) as int,
          (inv1Total + inv2Total + inv3Total) * 10);
    });

    test('شماره‌گذاری ترتیبی پس از مهاجرت ادامه می‌یابد (بدون تداخل)',
        () async {
      // شماره سند سراسری در سال مالی است (ایندکس یگانه fiscal_year_id +
      // doc_no)؛ کران doc:<سال> باید از بیشینه عبور کرده باشد
      final maxDoc = await db.customSelect(
        'SELECT COALESCE(MAX(doc_no), 0) AS m FROM documents',
      ).getSingle();
      final fyYear = await _currentFyYear(db);
      final docSeq = await db.customSelect(
        "SELECT next_no FROM number_sequences WHERE scope = 'doc:$fyYear'",
      ).getSingle();
      expect((docSeq.data['next_no'] ?? 0) as int,
          greaterThan((maxDoc.data['m'] ?? 0) as int));

      // کران‌های هر نوع سند هم برای جلوگیری از تداخل آینده بروز شده‌اند
      final maxSales = await db.customSelect(
        "SELECT COALESCE(MAX(doc_no), 0) AS m FROM documents WHERE doc_type = 'sales_invoice'",
      ).getSingle();
      final salesSeq = await db.customSelect(
        "SELECT next_no FROM number_sequences WHERE scope = 'sales_invoice:$fyYear'",
      ).getSingle();
      expect((salesSeq.data['next_no'] ?? 0) as int,
          greaterThan((maxSales.data['m'] ?? 0) as int));
    });
  });
}

Future<String> _currentFyYear(AppDb db) async {
  final fy = await db.customSelect(
    "SELECT start_j FROM fiscal_years WHERE status = 'open'",
  ).getSingle();
  return (fy.data['start_j'] as String).substring(0, 4);
}
