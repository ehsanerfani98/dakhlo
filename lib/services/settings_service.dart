// سرویس تنظیمات گروه‌بندی‌شده روی دیتابیس — تسک T15
// طبق docs/ARCHITECTURE_DESIGN.md §۳ (لایه services) و §۴.۱ جدول settings.
//
// قواعد:
// * کاتالوگ تنظیم‌ها (group+key) توسط Seed تعریف می‌شود (T12) و در فاز
//   تنظیمات کامل (T41) گسترش می‌یابد؛ نوشتن روی کلید ناموجود خطاست —
//   «تنظیمِ جدید تعریف‌کردن» مسؤولیت Seed/مهاجرت است، نه UI.
// * هر خواندن نوع را بررسی می‌کند؛ نخوردن نوع یعنی باگ کد فراخوان و
//   AppException با کد invalid_state پرتاب می‌شود (نه fallback خاموش).
// * نوشتن‌ها مقدار را فقط در ستون هم‌نوع می‌نویسند و updated_by/updated_at
//   را ثبت می‌کنند (دسترسی کاربر و زمان آخرین تغییر).
// * watch* برای UI واکنشی (T41) است — جریان drift روی تغییر جدول صادر می‌شود.
library;

import 'package:drift/drift.dart';

import '../core/result/result.dart';
import '../db/app_db.dart';

/// نوع مقدار تنظیم — هم‌تراز ستون value_typed.
enum SettingValueType {
  str('str'),
  int('int'),
  bool('bool');

  const SettingValueType(this.code);

  final String code;

  static SettingValueType? tryParse(String code) {
    for (final t in SettingValueType.values) {
      if (t.code == code) return t;
    }
    return null;
  }
}

/// نمای سطح سرویس از یک آیتم تنظیم — گروه/کلید/نوع + مقدار و توضیح فارسی.
class SettingItem {
  const SettingItem({
    required this.group,
    required this.key,
    required this.type,
    required this.titleFa,
    required this.descriptionFa,
    required this.isVisible,
    this.strValue,
    this.intValue,
    this.boolValue,
    this.updatedBy,
    this.updatedAt,
  });

  factory SettingItem.fromRow(Setting row) {
    final type = SettingValueType.tryParse(row.valueTyped);
    if (type == null) {
      throw AppException(AppError.invalidState(
        'نوع تنظیم «${row.group}.${row.key}» ناشناخته است: ${row.valueTyped}',
      ));
    }
    return SettingItem(
      group: row.group,
      key: row.key,
      type: type,
      strValue: row.valueStr,
      intValue: row.valueInt,
      boolValue: row.valueBool,
      titleFa: row.titleFa,
      descriptionFa: row.descriptionFa,
      isVisible: row.isVisible,
      updatedBy: row.updatedBy,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt),
    );
  }

  final String group;
  final String key;
  final SettingValueType type;
  final String? strValue;
  final int? intValue;
  final bool? boolValue;
  final String titleFa;
  final String descriptionFa;
  final bool isVisible;
  final int? updatedBy;
  final DateTime? updatedAt;

  @override
  String toString() => '$group.$key = ${strValue ?? intValue ?? boolValue}';
}

/// سرویس تنظیمات گروه‌بندی‌شده — تنها مسیر منطقی خواندن/نوشتن جدول settings.
/// متدهای عمومی `Result<T>` برمی‌گردانند؛ خطاهای داخلی با AppException پرتاب
/// و توسط tryRunAsync به Failure تبدیل می‌شود (قاعده §۳ سند طراحی).
class SettingsService {
  SettingsService(this._db);

  final AppDb _db;

  // ---------- خواندن ----------

  /// آیتم خام تنظیم؛ کلید ناموجود → null (حالت مورد انتظار، نه خطا).
  Future<SettingItem?> get(String group, String key) async {
    final row = await (_db.select(_db.settings)
          ..where((t) => t.group.equals(group) & t.key.equals(key)))
        .getSingleOrNull();
    return row == null ? null : SettingItem.fromRow(row);
  }

  /// خواندن تنظیم متنی — ناموجود → [fallback]؛ نوعِ ناهم‌خوان → خطا.
  Future<String> getStr(String group, String key,
      {String fallback = ''}) async {
    final item = await get(group, key);
    if (item == null) return fallback;
    _ensureType(item, SettingValueType.str);
    return item.strValue ?? fallback;
  }

  /// خواندن تنظیم عددی.
  Future<int> getInt(String group, String key, {int fallback = 0}) async {
    final item = await get(group, key);
    if (item == null) return fallback;
    _ensureType(item, SettingValueType.int);
    return item.intValue ?? fallback;
  }

  /// خواندن تنظیم بولی.
  Future<bool> getBool(String group, String key,
      {bool fallback = false}) async {
    final item = await get(group, key);
    if (item == null) return fallback;
    _ensureType(item, SettingValueType.bool);
    return item.boolValue ?? fallback;
  }

  /// همه تنظیم‌ها (پیش‌فرض: مرتب بر اساس group سپس key).
  Future<List<SettingItem>> getAll({bool onlyVisible = false}) async {
    final query = _db.select(_db.settings)
      ..orderBy([
        (t) => OrderingTerm.asc(t.group),
        (t) => OrderingTerm.asc(t.key),
      ]);
    if (onlyVisible) {
      query.where((t) => t.isVisible.equals(true));
    }
    final rows = await query.get();
    return rows.map(SettingItem.fromRow).toList();
  }

  /// تنظیم‌های یک گروه.
  Future<List<SettingItem>> getGroup(String group) async {
    final rows = await (_db.select(_db.settings)
          ..where((t) => t.group.equals(group))
          ..orderBy([(t) => OrderingTerm.asc(t.key)]))
        .get();
    return rows.map(SettingItem.fromRow).toList();
  }

  /// فهرست گروه‌های موجود (برای منوی تنظیمات).
  Future<List<String>> groups() async {
    final rows = await _db.select(_db.settings).get();
    return rows.map((r) => r.group).toSet().toList()..sort();
  }

  /// جریان واکنشی همه تنظیم‌ها — برای UI تنظیمات (T41).
  Stream<List<SettingItem>> watchAll({bool onlyVisible = false}) {
    final query = _db.select(_db.settings)
      ..orderBy([
        (t) => OrderingTerm.asc(t.group),
        (t) => OrderingTerm.asc(t.key),
      ]);
    if (onlyVisible) {
      query.where((t) => t.isVisible.equals(true));
    }
    return query.watch().map((rows) => rows.map(SettingItem.fromRow).toList());
  }

  /// جریان واکنشی تنظیم‌های یک گروه.
  Stream<List<SettingItem>> watchGroup(String group) {
    final query = _db.select(_db.settings)
      ..where((t) => t.group.equals(group))
      ..orderBy([(t) => OrderingTerm.asc(t.key)]);
    return query.watch().map((rows) => rows.map(SettingItem.fromRow).toList());
  }

  // ---------- نوشتن ----------

  /// نوشتن تنظیم متنی.
  Future<Result<void>> setStr(String group, String key, String value,
          {int? updatedBy}) =>
      tryRunAsync<void>(() async {
        await _write(
          group,
          key,
          SettingValueType.str,
          (now) => SettingsCompanion(
            valueStr: Value(value),
            updatedAt: Value(now),
            updatedBy: Value(updatedBy),
          ),
        );
      });

  /// نوشتن تنظیم عددی.
  Future<Result<void>> setInt(String group, String key, int value,
          {int? updatedBy}) =>
      tryRunAsync<void>(() async {
        await _write(
          group,
          key,
          SettingValueType.int,
          (now) => SettingsCompanion(
            valueInt: Value(value),
            updatedAt: Value(now),
            updatedBy: Value(updatedBy),
          ),
        );
      });

  /// نوشتن تنظیم بولی.
  Future<Result<void>> setBool(String group, String key, bool value,
          {int? updatedBy}) =>
      tryRunAsync<void>(() async {
        await _write(
          group,
          key,
          SettingValueType.bool,
          (now) => SettingsCompanion(
            valueBool: Value(value),
            updatedAt: Value(now),
            updatedBy: Value(updatedBy),
          ),
        );
      });

  /// هسته نوشتن — کلید باید موجود و نوع هم‌خوان باشد (خطاها → Result.failure).
  Future<void> _write(
    String group,
    String key,
    SettingValueType expected,
    SettingsCompanion Function(int now) companionBuilder,
  ) async {
    final row = await (_db.select(_db.settings)
          ..where((t) => t.group.equals(group) & t.key.equals(key)))
        .getSingleOrNull();
    if (row == null) {
      throw AppException(AppError.notFound('تنظیم', '$group.$key'));
    }
    final actual = SettingValueType.tryParse(row.valueTyped);
    if (actual != expected) {
      throw AppException(AppError.validation(
        'تنظیم «${row.titleFa}» از نوع ${expected.code} پذیرفته نیست — '
        'نوع ثبت‌شده آن ${row.valueTyped} است',
        details: {'group': group, 'key': key, 'actual': row.valueTyped},
      ));
    }
    await (_db.update(_db.settings)
          ..where((t) => t.group.equals(group) & t.key.equals(key)))
        .write(companionBuilder(DateTime.now().millisecondsSinceEpoch));
  }

  void _ensureType(SettingItem item, SettingValueType expected) {
    if (item.type != expected) {
      throw AppException(AppError.invalidState(
        'تنظیم «${item.titleFa}» (${item.group}.${item.key}) از نوع '
        '${expected.code} خوانده شد در حالی که نوع ثبت‌شده آن '
        '${item.type.code} است',
      ));
    }
  }
}

/// سرویس کلید/مقدار سیستمی (جدول app_meta) — نسخه اسکیما، فلگ مهاجرت
/// واحد پول، اطلاعات آخرین پشتیبان و ... . طبق توضیح جدول §۴.۱: از طریق
/// سرویس مدیریت می‌شود، نه UI.
class AppMetaService {
  AppMetaService(this._db);

  final AppDb _db;

  /// مقدار کلید سیستمی؛ ناموجود → null.
  Future<String?> get(String key) async {
    final row = await (_db.select(_db.appMeta)
          ..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  /// نوشتن/به‌روزرسانی upsert کلید سیستمی.
  Future<void> set(String key, {String? value}) {
    return _db.into(_db.appMeta).insertOnConflictUpdate(
          AppMetaCompanion.insert(key: key, value: Value(value)),
        );
  }

  /// حذف کلید سیستمی (برای پاک‌سازی فلگ‌های یک‌بارمصرف).
  Future<void> remove(String key) {
    return (_db.delete(_db.appMeta)..where((t) => t.key.equals(key))).go();
  }
}
