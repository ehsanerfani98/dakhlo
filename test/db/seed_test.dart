// تست Seed اولیه — تسک T12
// پوشش: اجرا و idempotency، صحت درخت سرفصل (سلسله‌مراتب/سطح/postable)،
// قواعد ارسال §۵.۲ با ارجاع به حساب‌های واقعی، سال مالی جاری شمسی،
// موجودیت‌های پیش‌فرض (صندوق/بانک/انبار/مدیر/نقش‌ها)، نرخ مالیات با هشدار،
// کران‌های شماره‌گذاری و تنظیمات پیش‌فرض.
import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shamsi_date/shamsi_date.dart';

import 'package:hesabinoo/db/app_db.dart';
import 'package:hesabinoo/db/seeds/chart_of_accounts.dart';
import 'package:hesabinoo/db/seeds/default_entities.dart';
import 'package:hesabinoo/db/seeds/default_settings.dart';
import 'package:hesabinoo/db/seeds/seed_runner.dart';

void main() {
  late AppDb db;
  late int jalaliYear;

  setUp(() {
    db = AppDb.forTesting(NativeDatabase.memory(), seedOnCreate: true);
    jalaliYear = Jalali.now().year;
  });

  tearDown(() => db.close());

  Future<int> countOf(dynamic table) async {
    final countExpr = countAll();
    final query = db.selectOnly(table)..addColumns([countExpr]);
    final row = await query.getSingle();
    return row.read(countExpr) ?? 0;
  }

  group('اجرای Seed و idempotency', () {
    test('شمارش ردیف‌های Seed با انتظار سازگار است', () async {
      // اولین کوئری، دیتابیس را باز و Seed را اجرا می‌کند
      expect(await countOf(db.accounts), countSeedAccounts());
      expect(await countOf(db.settings), seedSettings.length);
      expect(await countOf(db.users), 1);
      expect(await countOf(db.roles), 4);
      expect(await countOf(db.userRoles), 1);
      expect(await countOf(db.fiscalYears), 1);
      expect(await countOf(db.cashAccounts), 2);
      expect(await countOf(db.warehouses), 1);
      expect(await countOf(db.postingRules), 10);
      expect(await countOf(db.taxRates), 1);
      // ۱۲ نوع سند + voucher + دریافت + پرداخت + stock_move سراسری
      expect(await countOf(db.numberSequences), 16);
      // seed_v3_done + seed_v3_at
      expect(await countOf(db.appMeta), 2);
    });

    test('اجرای دوباره skip می‌کند و داده تکراری نمی‌سازد', () async {
      final before = await countOf(db.accounts);
      final result = await SeedRunner.run(db);
      expect(result.skipped, isTrue, reason: 'فلگ seed_v3_done باید برقرار باشد');
      expect(await countOf(db.accounts), before);
      expect(await countOf(db.settings), seedSettings.length);
    });

    test('فلگ اتمام در app_meta ثبت شده است', () async {
      final row = await (db.select(db.appMeta)
            ..where((tbl) => tbl.key.equals('seed_v3_done')))
          .getSingleOrNull();
      expect(row, isNotNull);
      expect(row!.value, '1');
    });
  });

  group('درخت سرفصل استاندارد', () {
    test('کدها یکتا و کامل مطابق داده Seed هستند', () async {
      final rows = await db.select(db.accounts).get();
      final codes = rows.map((r) => r.code).toSet();
      expect(codes.length, rows.length, reason: 'کد تکراری مجاز نیست');

      // همه کدهای درخت Seed در دیتابیس هستند
      final expectedCodes = <String>{};
      void walk(List<SeedAccount> nodes) {
        for (final n in nodes) {
          expectedCodes.add(n.code);
          walk(n.children);
        }
      }

      walk(seedChartOfAccounts);
      expect(codes, expectedCodes);
    });

    test('سلسله‌مراتب والد/فرزند، سطح و postable درست است', () async {
      final rows = await db.select(db.accounts).get();
      final byId = {for (final r in rows) r.id: r};

      // انتظارها مستقیم از درخت Seed — نه از خود ردیف‌ها
      final seedByCode = <String, SeedAccount>{};
      void walk(List<SeedAccount> nodes) {
        for (final n in nodes) {
          seedByCode[n.code] = n;
          walk(n.children);
        }
      }

      walk(seedChartOfAccounts);

      for (final r in rows) {
        final seed = seedByCode[r.code]!;
        expect(r.titleFa, seed.titleFa, reason: 'عنوان ${r.code}');
        expect(r.kind, seed.kind, reason: 'نوع ${r.code}');
        expect(r.level, seed.level, reason: 'سطح ${r.code}');
        expect(r.nature, seed.nature, reason: 'ماهیت ${r.code}');
        expect(r.isPostable, seed.postable, reason: 'postable ${r.code}');
        expect(r.isActive, isTrue);

        if (seed.kind == 'group') {
          expect(r.parentId, isNull, reason: 'گروه ${r.code} والد ندارد');
        } else {
          expect(r.parentId, isNotNull, reason: 'والد ${r.code}');
          final parent = byId[r.parentId]!;
          expect(r.code.startsWith(parent.code), isTrue,
              reason: 'کد ${r.code} باید با والد ${parent.code} شروع شود');
          expect(r.code.length - parent.code.length, 2);
        }

        // groupCode/kolCode استاندارد
        expect(r.groupCode, r.code.substring(0, 2));
        if (r.kind == 'group') {
          expect(r.kolCode, isNull);
        } else {
          expect(r.kolCode, r.code.substring(0, 4));
        }
      }

      // invariant ۳ §۴.۷: گروه/کل فقط جمع‌کننده
      final nonPostable = rows.where((r) => !r.isPostable).toList();
      expect(nonPostable.every((r) => r.kind == 'group' || r.kind == 'kol'),
          isTrue);
      final postable = rows.where((r) => r.isPostable).toList();
      expect(postable.every((r) => r.kind == 'moein'), isTrue);
    });

    test('سرفصل‌های کلیدی §۵.۲ با عنوان درست موجودند', () async {
      final rows = await db.select(db.accounts).get();
      final byCode = {for (final r in rows) r.code: r};
      const expectedTitles = {
        '110101': 'صندوق',
        '110102': 'بانک‌ها',
        '110201': 'حساب‌های دریافتنی تجاری (مشتریان)',
        '110202': 'اسناد دریافتنی (چک‌های در جریان وصول)',
        '110401': 'موجودی کالا (انبار)',
        '210101': 'حساب‌های پرداختنی تجاری (تأمین‌کنندگان)',
        '210102': 'اسناد پرداختنی (چک‌های پرداختی)',
        '210301': 'مالیات بر ارزش افزوده فروش (پرداختنی)',
        '310101': 'سرمایه (آورده مالک)',
        '410101': 'فروش کالا',
        '410103': 'فروش اینترنتی (آنلاین‌شاپ)',
        '420101': 'برگشت از فروش کالا',
        '510101': 'بهای تمام‌شده کالای فروش‌رفته',
        '610103': 'کارمزد پلتفرم‌های فروش آنلاین',
        '610301': 'کسری و زیان موجودی انبار',
      };
      for (final entry in expectedTitles.entries) {
        expect(byCode[entry.key]?.titleFa, entry.value,
            reason: 'سرفصل ${entry.key}');
      }
    });
  });

  group('قواعد ارسال پیش‌فرض §۵.۲', () {
    test('هر ۱۰ رویداد با نگاشت درست به سرفصل استاندارد موجودند', () async {
      final rules = await db.select(db.postingRules).get();
      final accounts = await db.select(db.accounts).get();
      final byId = {for (final a in accounts) a.id: a};

      final expected = {
        'sale_cash': ('110101', '410101'),
        'sale_credit': ('110201', '410101'),
        'cogs': ('510101', '110401'),
        'purchase': ('110401', '210101'),
        'purchase_return': ('210101', '420101'),
        'sales_return': ('420101', '110201'),
        'payment_receipt': ('110101', '110201'),
        'payment_issued': ('210101', '110101'),
        'expense': (null, '110101'),
        'check_bounced': ('110201', '110202'),
      };

      expect(rules.length, expected.length);
      for (final rule in rules) {
        final exp = expected[rule.event];
        expect(exp, isNotNull, reason: 'رویداد ناشناخته: ${rule.event}');
        final debitCode = rule.debitAccountId == null
            ? null
            : byId[rule.debitAccountId]!.code;
        final creditCode = rule.creditAccountId == null
            ? null
            : byId[rule.creditAccountId]!.code;
        expect((debitCode, creditCode), exp,
            reason: 'نگاشت رویداد ${rule.event}');
        expect(rule.isActive, isTrue);
        // همه حساب‌های ارجاع‌شده postable (معین) هستند
        for (final id in [rule.debitAccountId, rule.creditAccountId]) {
          if (id != null) {
            expect(byId[id]!.isPostable, isTrue);
            expect(byId[id]!.kind, 'moein');
          }
        }
      }
    });

    test('tafsiliSource طبق سند طراحی تنظیم شده است', () async {
      final rules = await db.select(db.postingRules).get();
      final byEvent = {for (final r in rules) r.event: r};
      expect(byEvent['sale_credit']!.tafsiliSource, 'party');
      expect(byEvent['cogs']!.tafsiliSource, 'product');
      expect(byEvent['purchase']!.tafsiliSource, 'party');
      expect(byEvent['check_bounced']!.tafsiliSource, 'party');
      expect(byEvent['sale_cash']!.tafsiliSource, isNull);
      expect(byEvent['expense']!.tafsiliSource, isNull);
    });
  });

  group('سال مالی جاری', () {
    test('دقیقاً یک سال باز با بازه کامل سال شمسی جاری', () async {
      final fys = await db.select(db.fiscalYears).get();
      expect(fys.length, 1);
      final fy = fys.single;
      expect(fy.status, 'open');
      expect(fy.startJ, '${'$jalaliYear'.padLeft(4, '0')}/01/01');

      final endMonthLen = Jalali(jalaliYear, 12, 1).monthLength;
      expect(fy.endJ, '${'$jalaliYear'.padLeft(4, '0')}/12/'
          '${'$endMonthLen'.padLeft(2, '0')}');

      // هم‌خوانی میلادی/شمسی (ذخیره دوگانه §۱.۲)
      final startG = DateTime.parse(fy.startG);
      final jFromG = Jalali.fromDateTime(startG);
      expect(jFromG.year, jalaliYear);
      expect(jFromG.month, 1);
      expect(jFromG.day, 1);

      final endG = DateTime.parse(fy.endG);
      final jEnd = Jalali.fromDateTime(endG);
      expect(jEnd.year, jalaliYear);
      expect(jEnd.month, 12);
      expect(jEnd.day, endMonthLen);
      expect(endG.isAfter(startG), isTrue);

      expect(fy.titleFa, contains('سال مالی'));
    });
  });

  group('موجودیت‌های پیش‌فرض', () {
    test('انبار اصلی، صندوق و بانک با مانده صفر', () async {
      final warehouses = await db.select(db.warehouses).get();
      expect(warehouses.length, 1);
      expect(warehouses.single.nameFa, 'انبار اصلی');
      expect(warehouses.single.kind, 'main');
      expect(warehouses.single.isActive, isTrue);

      final cashAccounts = await db.select(db.cashAccounts).get();
      final kinds = cashAccounts.map((c) => c.kind).toSet();
      expect(kinds, {'cash', 'bank'});
      for (final c in cashAccounts) {
        expect(c.openingBalance, 0,
            reason: 'مانده افتتاحیه فقط با سند رسمی وارد می‌شود');
        expect(c.isActive, isTrue);
      }
    });

    test('کاربر مدیر با hash نمک‌دار به نقش «مدیر» وصل است', () async {
      final users = await db.select(db.users).get();
      expect(users.length, 1);
      final admin = users.single;
      expect(admin.username, kAdminUsername);
      expect(admin.isActive, isTrue);

      // فرمت hash: sha256$<iterations>$<salt>$<hash>
      final parts = admin.passwordHash.split(r'$');
      expect(parts, hasLength(4));
      expect(parts[0], 'sha256');
      expect(int.parse(parts[1]), greaterThan(0));
      expect(parts[2], isNotEmpty);
      expect(parts[3], isNotEmpty);

      // verify با همان فرمول
      var digest =
          crypto.sha256.convert(utf8.encode('${parts[2]}_admin123'));
      final iterations = int.parse(parts[1]);
      for (var i = 1; i < iterations; i++) {
        digest = crypto.sha256.convert(digest.bytes);
      }
      expect(digest.toString(), parts[3]);

      // اتصال به نقش مدیر
      final roles = await db.select(db.roles).get();
      expect(roles.map((r) => r.nameFa).toSet(),
          {'مدیر', 'حسابدار', 'انباردار', 'فروشنده'});
      final adminRole = roles.firstWhere((r) => r.nameFa == 'مدیر');
      final links = await db.select(db.userRoles).get();
      expect(links.length, 1);
      expect(links.single.userId, admin.id);
      expect(links.single.roleId, adminRole.id);

      // مجوز مدیر شامل ماژول حسابداری با اقدام قطعی‌سازی است
      final perms =
          (jsonDecode(adminRole.permissions) as List).cast<Map>();
      final accounting = perms
          .where((p) => p['module'] == 'accounting')
          .cast<Map>()
          .toList();
      expect(accounting, hasLength(1));
      expect((accounting.single['actions'] as List), contains('confirm'));
    });

    test('نرخ مالیات پیش‌فرض ۱۰٪ با هشدار به‌روزرسانی', () async {
      final rates = await db.select(db.taxRates).get();
      expect(rates.length, 1);
      final vat = rates.single;
      expect(vat.ratePercent, 10.0);
      expect(vat.kind, 'vat');
      expect(vat.isDefault, isTrue);
      expect(vat.fromDate, '1403/01/01');
      expect(vat.note, contains('قابل تنظیم'));
    });

    test('کران‌های شماره‌گذاری سالانه و سراسری', () async {
      final seqs = await db.select(db.numberSequences).get();
      final byScope = {for (final s in seqs) s.scope: s};
      final y = '$jalaliYear'.padLeft(4, '0');

      for (final docType in [
        'sales_invoice',
        'purchase_invoice',
        'pre_invoice_sales',
        'pre_invoice_purchase',
        'order_sales',
        'order_purchase',
        'sales_return',
        'purchase_return',
        'opening_stock',
        'adjustment_in',
        'adjustment_out',
        'transfer',
      ]) {
        final s = byScope['$docType:$y'];
        expect(s, isNotNull, reason: 'کران $docType:$y');
        expect(s!.nextNo, 1);
        expect(s.padding, 5);
      }

      final voucher = byScope['voucher:$y']!;
      expect(voucher.nextNo, 1);
      expect(byScope['stock_move'], isNotNull);
      expect(byScope['payment_receipt:$y']!.prefix, 'REC');
      expect(byScope['payment_issued:$y']!.prefix, 'PAY');
    });
  });

  group('تنظیمات پیش‌فرض', () {
    test('همه آیتم‌ها عنوان و توضیح فارسی دارند', () async {
      final rows = await db.select(db.settings).get();
      expect(rows.length, seedSettings.length);
      for (final r in rows) {
        expect(r.titleFa, isNotEmpty, reason: '${r.group}.${r.key}');
        expect(r.descriptionFa, isNotEmpty, reason: '${r.group}.${r.key}');
        expect(r.isVisible, isTrue);
      }
    });

    test('مقادیر کلیدی با انتظار موتورها هم‌خوان است', () async {
      final rows = await db.select(db.settings).get();
      final byKey = {for (final r in rows) '${r.group}.${r.key}': r};

      expect(byKey['warehouse.allow_negative_stock']!.valueBool, isFalse);
      expect(
          byKey['warehouse.allow_negative_stock']!.valueTyped, 'bool');
      expect(byKey['warehouse.default_valuation_method']!.valueStr, 'wa');
      expect(byKey['general.currency_display']!.valueStr, 'toman');
      expect(byKey['sale.default_payment_kind']!.valueStr, 'cash');
      expect(byKey['sale.auto_post_on_confirm']!.valueBool, isTrue);
      expect(byKey['store.business_type']!.valueStr, 'general');
      expect(
          byKey['security.admin_must_change_password']!.valueBool, isTrue);
      expect(byKey['security.audit_log_enabled']!.valueBool, isTrue);
      expect(byKey['backup.auto_backup_enabled']!.valueBool, isTrue);
      expect(byKey['checks.due_reminder_days']!.valueInt, 3);
    });
  });

  group('hashPassword', () {
    test('پایدار با نمک ثابت و متفاوت با نمک دیگر', () {
      final a = hashPassword('secret123', salt: 'abc');
      final b = hashPassword('secret123', salt: 'abc');
      expect(a, b);
      final c = hashPassword('secret123', salt: 'xyz');
      expect(c, isNot(a));
      final d = hashPassword('secret124', salt: 'abc');
      expect(d, isNot(a));
    });

    test('متن فارسی را بدون خرابی hash می‌کند', () {
      final h1 = hashPassword('رمزفارسی۱۲۳', salt: 'فارسی');
      final h2 = hashPassword('رمزفارسی۱۲۳', salt: 'فارسی');
      expect(h1, h2);
      expect(h1.startsWith('sha256\$'), isTrue);
    });
  });
}
