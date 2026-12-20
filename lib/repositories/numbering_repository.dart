// ریپازیتوری شماره‌گذاری ترتیبی — تسک T14
// تنها مسیر دسترسی به جدول number_sequences (قاعده §۳ سند طراحی:
// «repositories = DAOهای Drift، تنها مسیر داده»).
//
// تضمین‌ها:
// * اتمی بودن: هر تخصیص SELECT + UPDATE در یک تراکنش drift انجام می‌شود؛
//   اگر فراخوانی داخل تراکنش سرویسِ بالاتر باشد، drift همان تراکنش را
//   ادامه می‌دهد (nested = savepoint) — پس شماره فقط با موفقیت کل عملیات
//   مصرف می‌شود و در Rollback برمی‌گردد.
// * یکتایی: SQLite نوشتن‌ها را سری می‌کند؛ دو تخصیص هم‌زمان هرگز یک
//   شماره نمی‌گیرند.
// * شماره‌ها هرگز بازیافت نمی‌شوند: مقدار next_no فقط جلو می‌رود
//   (setNext ابزار هم‌ترازسازی است، نه حذف).
library;

import 'package:drift/drift.dart';

import '../core/numbering/numbering.dart';
import '../core/result/result.dart';
import '../db/app_db.dart';

class NumberingRepository {
  NumberingRepository(this._db);

  final AppDb _db;

  /// تخصیص شماره بعدی برای [scope].
  ///
  /// اگر کران وجود نداشته باشد و [createIfMissing] درست باشد، با
  /// [prefix]/[padding] داده‌شده ساخته و شماره ۱ تخصیص می‌یابد؛ در غیر
  /// این صورت AppException با پیام فارسی پرتاب می‌شود.
  Future<AllocatedNumber> allocate(
    String scope, {
    String? prefix,
    int padding = 5,
    bool createIfMissing = true,
  }) {
    return _db.transaction(() async {
      final seq = await (_db.select(_db.numberSequences)
            ..where((t) => t.scope.equals(scope)))
          .getSingleOrNull();
      if (seq == null) {
        if (!createIfMissing) {
          throw AppException(AppError.notFound('کران شماره‌گذاری', scope));
        }
        await _db.into(_db.numberSequences).insert(
              NumberSequencesCompanion.insert(
                scope: scope,
                prefix: Value(prefix),
                padding: Value(padding),
              ),
            );
        return AllocatedNumber(
          scope: scope,
          number: 1,
          prefix: prefix,
          padding: padding,
        );
      }
      final number = seq.nextNo;
      await (_db.update(_db.numberSequences)
            ..where((t) => t.scope.equals(scope)))
          .write(NumberSequencesCompanion(nextNo: Value(number + 1)));
      return AllocatedNumber(
        scope: scope,
        number: number,
        prefix: seq.prefix,
        padding: seq.padding,
      );
    });
  }

  /// تخصیص با مشخصات پیش‌فرض Seed (پیشوند/پدینگ درست برای هر scope) —
  /// کران ناموجود خودکار ساخته می‌شود.
  Future<AllocatedNumber> allocateAuto(String scope) {
    final (prefix, padding) = NumberScopes.defaultSpec(scope);
    return allocate(scope, prefix: prefix, padding: padding);
  }

  /// خواندن شماره بعدی بدون مصرف — برای پیش‌نمایش UI.
  /// کران ناموجود → [fallback] (پیش‌فرض ۱).
  Future<int> peek(String scope, {int fallback = 1}) async {
    final seq = await (_db.select(_db.numberSequences)
          ..where((t) => t.scope.equals(scope)))
        .getSingleOrNull();
    return seq?.nextNo ?? fallback;
  }

  /// تعیین مستقیم شماره بعدی — فقط برای هم‌ترازسازی (مهاجرت/تعمیر
  /// داده/ورود اولیه). بخشی از جریان عادی ثبت سند نیست.
  Future<void> setNext(String scope, int number) {
    return _db.transaction(() async {
      if (number < 1) {
        throw AppException(
          AppError.invalidState('شماره بعدی باید حداقل ۱ باشد'),
        );
      }
      final seq = await (_db.select(_db.numberSequences)
            ..where((t) => t.scope.equals(scope)))
          .getSingleOrNull();
      if (seq == null) {
        throw AppException(AppError.notFound('کران شماره‌گذاری', scope));
      }
      await (_db.update(_db.numberSequences)
            ..where((t) => t.scope.equals(scope)))
          .write(NumberSequencesCompanion(nextNo: Value(number)));
    });
  }

  /// اطمینان از وجود کران (بدون تخصیص شماره) — idempotent.
  Future<void> ensureScope(
    String scope, {
    String? prefix,
    int padding = 5,
  }) {
    return _db.transaction(() async {
      final seq = await (_db.select(_db.numberSequences)
            ..where((t) => t.scope.equals(scope)))
          .getSingleOrNull();
      if (seq == null) {
        await _db.into(_db.numberSequences).insert(
              NumberSequencesCompanion.insert(
                scope: scope,
                prefix: Value(prefix),
                padding: Value(padding),
              ),
            );
      }
    });
  }
}
