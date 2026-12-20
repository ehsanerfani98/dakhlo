// تست ریپازیتوری شماره‌گذاری — تسک T14
// پوشش: توالی شماره‌ها، پدینگ/پیشوند، ایزولاسیون scope ها، peek/setNext/
// ensureScope، تخصیص هم‌زمان (یکتایی) و Rollback شماره در شکست تراکنش
// بیرونی — تضمین «شماره هرگز بازیافت/تکرار نمی‌شود».
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shamsi_date/shamsi_date.dart';

import 'package:hesabinoo/core/constants/domain_constants.dart';
import 'package:hesabinoo/core/numbering/numbering.dart';
import 'package:hesabinoo/core/result/result.dart';
import 'package:hesabinoo/db/app_db.dart';
import 'package:hesabinoo/repositories/numbering_repository.dart';

void main() {
  late AppDb db;
  late NumberingRepository repo;
  late int jalaliYear;

  setUp(() {
    db = AppDb.forTesting(NativeDatabase.memory(), seedOnCreate: true);
    repo = NumberingRepository(db);
    jalaliYear = Jalali.now().year;
  });

  tearDown(() => db.close());

  Future<NumberSequence?> rowOf(String scope) {
    final q = db.select(db.numberSequences)
      ..where((t) => t.scope.equals(scope));
    return q.getSingleOrNull();
  }

  group('توالی و قالب — روی کران‌های Seed', () {
    test('اولین شماره ۱ و قالب پنج‌رقمی است', () async {
      final n = await repo.allocate(
        NumberScopes.document(DocType.salesInvoice.code, jalaliYear),
      );
      expect(n.number, 1);
      expect(n.formatted, '00001');
      expect(n.prefix, isNull);
      expect(n.padding, 5);
    });

    test('شماره‌ها ترتیبی جلو می‌روند و هیچ تکراری نمی‌آید', () async {
      final scope =
          NumberScopes.document(DocType.purchaseInvoice.code, jalaliYear);
      final numbers = [
        for (var i = 0; i < 5; i++) (await repo.allocate(scope)).number,
      ];
      expect(numbers, [1, 2, 3, 4, 5]);
      expect((await rowOf(scope))!.nextNo, 6);
    });

    test('رسید دریافت پیشوند REC دارد', () async {
      final n = await repo.allocateAuto(
        NumberScopes.paymentReceipt(jalaliYear),
      );
      expect(n.formatted, 'REC00001');
      expect(n.prefix, 'REC');
    });

    test('رسید پرداخت پیشوند PAY دارد', () async {
      final n = await repo.allocateAuto(
        NumberScopes.paymentIssued(jalaliYear),
      );
      expect(n.formatted, 'PAY00001');
    });

    test('کاردکس انبار — پدینگ هفت‌رقمی و مستقل از سال', () async {
      final a = await repo.allocateAuto(NumberScopes.stockMove);
      final b = await repo.allocateAuto(NumberScopes.stockMove);
      expect(a.formatted, '0000001');
      expect(b.formatted, '0000002');
    });

    test('سند حسابداری — scope مستقل از اسناد تجاری', () async {
      final v = await repo.allocate(NumberScopes.voucher(jalaliYear));
      final d = await repo.allocate(
        NumberScopes.document(DocType.salesInvoice.code, jalaliYear),
      );
      expect(v.number, 1);
      expect(d.number, 1);
    });
  });

  group('ایزولاسیون scope ها', () {
    test('دو سال مالی مستقل‌اند', () async {
      final thisYear = await repo.allocate(
        NumberScopes.document(DocType.salesInvoice.code, jalaliYear),
      );
      final nextYear = await repo.allocate(
        NumberScopes.document(DocType.salesInvoice.code, jalaliYear + 1),
      );
      expect(thisYear.number, 1);
      expect(nextYear.number, 1);
    });

    test('دو نوع سند در یک سال مستقل‌اند', () async {
      final invoice = await repo.allocate(
        NumberScopes.document(DocType.salesInvoice.code, jalaliYear),
      );
      final ret = await repo.allocate(
        NumberScopes.document(DocType.salesReturn.code, jalaliYear),
      );
      expect(invoice.number, 1);
      expect(ret.number, 1);
    });
  });

  group('کران ناشناخته', () {
    test('با createIfMissing=false خطای فارسی می‌دهد', () async {
      expect(
        () => repo.allocate('unknown_scope', createIfMissing: false),
        throwsA(
          isA<AppException>().having(
            (e) => e.error.code,
            'code',
            'not_found',
          ),
        ),
      );
    });

    test('با createIfMissing=true ساخته و شماره ۱ می‌دهد', () async {
      final n = await repo.allocate(
        'custom:9999',
        prefix: 'X',
        padding: 3,
      );
      expect(n.number, 1);
      expect(n.formatted, 'X001');
    });

    test('allocateAuto برای هر scope ناشناخته مشخصات عمومی می‌دهد', () async {
      final n = await repo.allocateAuto('custom:9999');
      expect(n.formatted, '00001');
      expect(n.padding, 5);
    });
  });

  group('peek / setNext / ensureScope', () {
    test('peek مصرف نمی‌کند', () async {
      final scope =
          NumberScopes.document(DocType.salesInvoice.code, jalaliYear);
      await repo.allocate(scope);
      expect(await repo.peek(scope), 2);
      expect(await repo.peek(scope), 2);
      final n = await repo.allocate(scope);
      expect(n.number, 2);
    });

    test('peek روی کران ناموجود fallback می‌دهد', () async {
      expect(await repo.peek('nope'), 1);
      expect(await repo.peek('nope', fallback: 99), 99);
    });

    test('setNext برای هم‌ترازسازی — ادامه از عدد تنظیم‌شده', () async {
      final scope =
          NumberScopes.document(DocType.salesInvoice.code, jalaliYear);
      // شبیه‌سازی داده موجود: ۷ فاکتور قبلی، کران را ۸ می‌گذاریم
      await repo.setNext(scope, 8);
      final n = await repo.allocate(scope);
      expect(n.number, 8);
      expect(await repo.peek(scope), 9);
    });

    test('setNext با عدد نامعتبر رد می‌شود', () async {
      final scope =
          NumberScopes.document(DocType.salesInvoice.code, jalaliYear);
      expect(
        () => repo.setNext(scope, 0),
        throwsA(isA<AppException>()),
      );
    });

    test('setNext روی کران ناموجود خطای فارسی می‌دهد', () async {
      expect(
        () => repo.setNext('nope', 5),
        throwsA(
          isA<AppException>().having(
            (e) => e.error.message,
            'message',
            contains('کران شماره‌گذاری'),
          ),
        ),
      );
    });

    test('ensureScope idempotent است و شماره مصرف نمی‌کند', () async {
      final scope = 'ensured:1';
      await repo.ensureScope(scope, prefix: 'E', padding: 4);
      await repo.ensureScope(scope, prefix: 'E', padding: 4);
      final row = await rowOf(scope);
      expect(row, isNotNull);
      expect(row!.prefix, 'E');
      expect(row.padding, 4);
      expect(row.nextNo, 1);
    });
  });

  group('اتمی بودن و هم‌زمانی', () {
    test('تخصیص‌های هم‌زمان — همه یکتا و بدون گپ', () async {
      final scope =
          NumberScopes.document(DocType.salesInvoice.code, jalaliYear);
      final results = await Future.wait(
        List.generate(10, (_) => repo.allocate(scope)),
      );
      final numbers = results.map((r) => r.number).toSet();
      expect(numbers.length, 10, reason: 'همه شماره‌ها باید یکتا باشند');
      expect(numbers, {1, 2, 3, 4, 5, 6, 7, 8, 9, 10});
      expect(await repo.peek(scope), 11);
    });

    test('شکست تراکنش بیرونی — شماره مصرف‌شده برمی‌گردد', () async {
      final scope =
          NumberScopes.document(DocType.salesInvoice.code, jalaliYear);
      final before = await repo.peek(scope);

      try {
        await db.transaction<void>(() async {
          await repo.allocate(scope); // شماره ۱ مصرف می‌شود
          throw AppException(
            AppError.invalidState('شبیه‌سازی خطای بیزینسی'),
          );
        });
        fail('نباید به اینجا برسیم');
      } on AppException {
        // انتظار‌شده — تراکنش کامل Rollback شده است
      }

      expect(await repo.peek(scope), before,
          reason: 'Rollback باید شماره را برگرداند');
      final n = await repo.allocate(scope);
      expect(n.number, 1);
    });
  });
}
