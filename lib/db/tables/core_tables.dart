// جدول‌های هسته و زیرساخت — Schema نسخه ۳
// طبق docs/ARCHITECTURE_DESIGN.md §۴.۱
// قواعد کلی: PK autoincrement (جز app_meta)، created_at/updated_at به‌صورت
// epoch میلی‌ثانیه، همه FK ها با ON DELETE RESTRICT، همه مبالغ INTEGER ریال.
import 'package:drift/drift.dart';

import 'common.dart';

/// کلید/مقدارهای سیستمی: نسخه اسکیما، فلگ مهاجرت واحد پول (currency_conv_done)،
/// اطلاعات آخرین پشتیبان و ... — از طریق سرویس مدیریت می‌شود، نه UI.
class AppMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text().nullable()();

  @override
  Set<Column> get primaryKey => {key};
}

/// تنظیمات ۲۰ گروهی نیازنامه با توضیح فارسی هر آیتم.
/// [group] گروه تنظیم (sale/purchase/warehouse/accounting/checks/...)
/// [valueTyped] نوع مقدار: str/int/bool — در سرویس تنظیمات تفسیر می‌شود.
@TableIndex(name: 'idx_settings_group', columns: {#group})
class Settings extends Table with IdTimestamps {
  TextColumn get group => text()();
  TextColumn get key => text()();
  TextColumn get valueTyped => text()();
  TextColumn get valueStr => text().nullable()();
  IntColumn get valueInt => integer().nullable()();
  BoolColumn get valueBool => boolean().nullable()();
  TextColumn get titleFa => text()();
  TextColumn get descriptionFa => text()();
  BoolColumn get isVisible => boolean().withDefault(const Constant(true))();
  IntColumn get updatedBy => integer().nullable().customConstraint(
        'REFERENCES users(id) ON DELETE RESTRICT',
      )();

  @override
  List<Set<Column>> get uniqueKeys => [
        {group, key}
      ];
}

/// کاربران سیستم — رمز با hash نمک‌دار (T15).
class Users extends Table with IdTimestamps {
  TextColumn get username => text().unique()();
  TextColumn get displayName => text()();
  TextColumn get passwordHash => text()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get lastLogin => integer().nullable()();
}

/// نقش‌های RBAC؛ نقش‌های پیش‌فرض: مدیر، حسابدار، انباردار، فروشنده.
/// [permissions] JSON دانه‌ای: [{"module":"sales","actions":["view","create"]}]
class Roles extends Table with IdTimestamps {
  TextColumn get nameFa => text()();
  TextColumn get permissions => text()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

/// رابط n:n کاربر/نقش.
class UserRoles extends Table with IdTimestamps {
  IntColumn get userId =>
      integer().customConstraint('REFERENCES users(id) ON DELETE RESTRICT')();
  IntColumn get roleId =>
      integer().customConstraint('REFERENCES roles(id) ON DELETE RESTRICT')();

  @override
  List<Set<Column>> get uniqueKeys => [
        {userId, roleId}
      ];
}

/// تاریخچه همه عملیات حساس (ایجاد/اصلاح/حذف/قطعی‌سازی/ورود) — از روز اول.
/// [at] زمان دقیق عملیات (علاوه بر createdAt مشترک).
@TableIndex(name: 'idx_audit_entity', columns: {#entity, #entityId})
@TableIndex(name: 'idx_audit_at', columns: {#at})
class AuditLog extends Table with IdTimestamps {
  IntColumn get userId => integer().nullable().customConstraint(
        'REFERENCES users(id) ON DELETE RESTRICT',
      )();
  TextColumn get action => text()(); // create/update/delete/confirm/login/...
  TextColumn get entity => text()();
  IntColumn get entityId => integer().nullable()();
  TextColumn get beforeJson => text().nullable()();
  TextColumn get afterJson => text().nullable()();
  IntColumn get at =>
      integer().clientDefault(() => DateTime.now().millisecondsSinceEpoch)();
}

/// سال مالی — فقط یک سال باز هم‌زمان (invariant در سرویس، T37).
/// [closingVoucherId] سند اختتامیه پس از بستن سال.
class FiscalYears extends Table with IdTimestamps {
  TextColumn get titleFa => text()();
  TextColumn get startG => text()(); // yyyy-MM-dd
  TextColumn get endG => text()();
  TextColumn get startJ => text()(); // yyyy/MM/dd شمسی
  TextColumn get endJ => text()();
  TextColumn get status => text().withDefault(const Constant('open'))();
  IntColumn get closingVoucherId => integer().nullable().customConstraint(
        'REFERENCES journal_entries(id) ON DELETE RESTRICT',
      )();
}

/// شماره‌گذاری ترتیبی و یکتا — جایگزین الگوریتم millis نسخه فعلی.
/// [scope] نمونه: «sales_invoice:<سال>»، «voucher:<سال>»، «stock_move».
class NumberSequences extends Table with IdTimestamps {
  TextColumn get scope => text().unique()();
  TextColumn get prefix => text().nullable()();
  IntColumn get nextNo => integer().withDefault(const Constant(1))();
  IntColumn get padding => integer().withDefault(const Constant(0))();
}
