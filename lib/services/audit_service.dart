// سرویس تاریخچه عملیات حساس (Audit Log) — تسک T15
// طبق docs/ARCHITECTURE_DESIGN.md §۳ (لایه services) و جدول audit_log §۴.۱.
//
// قواعد:
// * ثبت رخداد تابع تنظیم security.audit_log_enabled است (Seed پیش‌فرض روشن) —
//   اگر خاموش باشد هیچ رکوردی نوشته نمی‌شود و record مقدار false می‌دهد.
// * شکست فنی ثبت هرگز جریان اصلی عملیات را نمی‌شکند (false برمی‌گردد) —
//   «لاگ نباید کسب‌وکار را بشکند»؛ ولی نتیجه در تست‌ها قابل مشاهده است.
// * رخدادها حذف/ویرایش نمی‌شوند — audit فقط append-only است.
// * فیلدهای before/after به‌صورت JSON متن ذخیره می‌شوند (ساختار آزاد) و
//   خواننده‌ها با AuditEntry.before/after به Map رمزگشایی‌شده می‌رسند.
library;

import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/app_db.dart';
import 'settings_service.dart';

/// رخدادهای استاندارد audit — مقادیر ثابت برای جلوگیری از خطای تایپی؛
/// رخدادهای ماژولی بعدی (مثلاً warehouse_adjust) هم از همین الگو پیروی می‌کنند.
abstract final class AuditActions {
  static const String create = 'create';
  static const String update = 'update';
  static const String delete = 'delete';
  static const String confirm = 'confirm';
  static const String login = 'login';
  static const String loginFailed = 'login_failed';
  static const String logout = 'logout';
  static const String passwordChanged = 'password_changed';
  static const String passwordReset = 'password_reset';
  static const String roleAssigned = 'role_assigned';
  static const String roleRevoked = 'role_revoked';
}

/// یک رخداد تاریخچه — نمای سطح سرویس از یک ردیف audit_log.
class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.userId,
    required this.action,
    required this.entity,
    required this.entityId,
    required this.beforeJson,
    required this.afterJson,
    required this.at,
  });

  factory AuditEntry.fromRow(AuditLogData row) => AuditEntry(
        id: row.id,
        userId: row.userId,
        action: row.action,
        entity: row.entity,
        entityId: row.entityId,
        beforeJson: row.beforeJson,
        afterJson: row.afterJson,
        at: DateTime.fromMillisecondsSinceEpoch(row.at),
      );

  final int id;
  final int? userId;
  final String action;
  final String entity;
  final int? entityId;
  final String? beforeJson;
  final String? afterJson;
  final DateTime at;

  /// وضعیت پیش از عملیات (رمزگشایی‌شده) — JSON خراب → null.
  Map<String, Object?>? get before => _decode(beforeJson);

  /// وضعیت پس از عملیات (رمزگشایی‌شده) — JSON خراب → null.
  Map<String, Object?>? get after => _decode(afterJson);

  static Map<String, Object?>? _decode(String? json) {
    if (json == null || json.isEmpty) return null;
    try {
      final decoded = jsonDecode(json);
      return decoded is Map<String, Object?> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  @override
  String toString() =>
      'AuditEntry(#$id $action $entity#$entityId user=$userId at=$at)';
}

/// فیلترهای پرس‌وجوی تاریخچه — هر فیلد اختیاری؛ null یعنی بدون فیلتر.
/// (سازنده عمداً غیرconst است تا فراخوانی‌ها با مقادیر ترکیبی راحت باشد.)
class AuditQuery {
  AuditQuery({
    this.userId,
    this.action,
    this.entity,
    this.entityId,
    this.from,
    this.to,
    this.limit = 100,
    this.offset = 0,
  });

  final int? userId;
  final String? action;
  final String? entity;
  final int? entityId;

  /// بازه زمانی inclusive (بر پایه ستون at).
  final DateTime? from;
  final DateTime? to;

  final int limit;
  final int offset;
}

/// سرویس Audit Log — ثبت و پرس‌وجوی رخدادهای حساس از روز اول.
class AuditService {
  AuditService(this._db, this._settings);

  final AppDb _db;
  final SettingsService _settings;

  /// ثبت یک رخداد حساس.
  ///
  /// * تنظیم خاموش یا شکست فنی → false (بدون شکستن جریان اصلی)؛
  /// * موفق → true. زمان رخداد (at) به‌صورت خودکار ثبت می‌شود.
  Future<bool> record({
    int? userId,
    required String action,
    required String entity,
    int? entityId,
    Map<String, Object?>? before,
    Map<String, Object?>? after,
  }) async {
    try {
      final enabled = await _settings.getBool(
        'security',
        'audit_log_enabled',
        fallback: true,
      );
      if (!enabled) return false;
      await _db.into(_db.auditLog).insert(
            AuditLogCompanion.insert(
              userId: Value(userId),
              action: action,
              entity: entity,
              entityId: Value(entityId),
              beforeJson: Value(before == null ? null : jsonEncode(before)),
              afterJson: Value(after == null ? null : jsonEncode(after)),
            ),
          );
      return true;
    } catch (_) {
      // ثبت audit نباید عملیات اصلی را بشکند؛ هر خطا → بدون ثبت.
      return false;
    }
  }

  /// پرس‌وجوی فیلتردار — مرتب نزولی بر اساس زمان (و id به‌عنوان مرتب‌ساز
  /// پایدار برای رخدادهای هم‌زمان).
  ///
  /// نکته drift: فراخوانی where روی یک statement فقط یک‌بار مجاز است؛
  /// همه فیلترها در یک عبارت با «&» ترکیب می‌شوند.
  Future<List<AuditEntry>> query(AuditQuery q) async {
    final filters = <Expression<bool>>[];
    if (q.userId != null) {
      filters.add(_db.auditLog.userId.equals(q.userId!));
    }
    if (q.action != null) {
      filters.add(_db.auditLog.action.equals(q.action!));
    }
    if (q.entity != null) {
      filters.add(_db.auditLog.entity.equals(q.entity!));
    }
    if (q.entityId != null) {
      filters.add(_db.auditLog.entityId.equals(q.entityId!));
    }
    if (q.from != null) {
      filters.add(
        _db.auditLog.at.isBiggerOrEqualValue(q.from!.millisecondsSinceEpoch),
      );
    }
    if (q.to != null) {
      filters.add(
        _db.auditLog.at.isSmallerOrEqualValue(q.to!.millisecondsSinceEpoch),
      );
    }

    final query = _db.select(_db.auditLog);
    if (filters.isNotEmpty) {
      query.where((_) => filters.reduce((a, b) => a & b));
    }
    query.orderBy([
      (_) => [
            OrderingTerm.desc(_db.auditLog.at),
            OrderingTerm.desc(_db.auditLog.id),
          ],
    ]);
    query.limit(q.limit, offset: q.offset);
    final rows = await query.get();
    return rows.map(AuditEntry.fromRow).toList();
  }

  /// آخرین رخدادها — برای داشبورد/مرکز هشدارها (T43).
  Future<List<AuditEntry>> recent({int limit = 50, int? userId}) =>
      query(AuditQuery(limit: limit, userId: userId));
}
