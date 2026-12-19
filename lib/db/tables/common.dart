// ستون‌های مشترک همه جدول‌های Schema نسخه ۳
// طبق قاعده عمومی §۴ سند طراحی: «همه جدول‌ها id INTEGER PK AUTOINCREMENT،
// created_at/updated_at epoch». جدول app_meta استثناست (کلید PK متنی).
import 'package:drift/drift.dart';

/// شناسه خودکار + زمان‌های ایجاد/به‌روزرسانی (epoch میلی‌ثانیه).
mixin IdTimestamps on Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get createdAt => integer().clientDefault(
        () => DateTime.now().millisecondsSinceEpoch,
      )();
  IntColumn get updatedAt => integer().clientDefault(
        () => DateTime.now().millisecondsSinceEpoch,
      )();
}
