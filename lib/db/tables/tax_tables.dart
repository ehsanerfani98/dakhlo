// جدول‌های مالیات و مؤدیان — Schema نسخه ۳
// طبق docs/ARCHITECTURE_DESIGN.md §۴.۸
// نرخ مالیات هاردکد نمی‌شود؛ مقدار پیش‌فرض فقط در Seed با هشدار
// «مطابق آخرین مصوبه به‌روزرسانی شود» (قاعده ۱۰ اجرایی نیازنامه).
import 'package:drift/drift.dart';

import 'common.dart';

/// نرخ مالیات قابل تنظیم (پیش‌فرض مطابق قانون جاری در زمان Seed).
@DataClassName('TaxRate')
class TaxRates extends Table with IdTimestamps {
  TextColumn get nameFa => text()();
  RealColumn get ratePercent => real()();
  TextColumn get kind =>
      text().withDefault(const Constant('vat'))(); // vat/other
  TextColumn get fromDate => text().nullable()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  TextColumn get note => text().nullable()();
}

/// صف ارسال و وضعیت پیگیری مؤدیان — ساختار از فاز ۵؛ ارسال واقعی فقط با
/// مستندات رسمی سامانه و اطلاعات کاربر (تا آن زمان ماژول در حالت آماده).
@DataClassName('MoadianInvoice')
class MoadianInvoices extends Table with IdTimestamps {
  IntColumn get docId => integer().customConstraint(
        'REFERENCES documents(id) ON DELETE RESTRICT',
      )();
  TextColumn get subjectType => text().nullable()();
  // not_sent/queued/sent/failed/canceled
  TextColumn get sendStatus => text().withDefault(const Constant('not_sent'))();
  TextColumn get moadianUid => text().nullable()();
  TextColumn get referenceNumber => text().nullable()();
  TextColumn get errorMessage => text().nullable()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  IntColumn get sentAt => integer().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {docId}
      ];
}
