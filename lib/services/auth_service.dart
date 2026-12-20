// سرویس احراز هویت — ورود/رمز عبور/نشست — تسک T15
// طبق docs/ARCHITECTURE_DESIGN.md §۳ (لایه services) و جدول users §۴.۱.
//
// قواعد امنیتی:
// * فرمت hash همان فرمت Seed است: sha256$<iterations>$<salt>$<hash>
//   (default_entities.hashPassword) — verify با همان فرمول انجام می‌شود و
//   مقایسه hash زمان‌ثابت است تا حمله زمان‌سنجی ممکن نشود.
// * پیام ورود ناموفق عمومی است («نام کاربری یا رمز عبور نادرست است») تا
//   وجود/عدم وجود کاربر افشا نشود؛ فقط کاربرِ موجود ولی غیرفعال پیام روشن
//   می‌گیرد.
// * هر ورود موفق/ناموفق/تغییر رمز در Audit ثبت می‌شود (security.audit_log_enabled).
// * تغییر رمز مدیر، فلگ security.admin_must_change_password را خاموش می‌کند
//   تا هشدار «تغییر رمز اولیه» برداشته شود (هم‌تراز توضیح تنظیم در Seed).
library;

import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/drift.dart';

import '../core/result/result.dart';
import '../db/app_db.dart';
import '../db/seeds/default_entities.dart' show hashPassword, kAdminUsername;
import 'audit_service.dart';
import 'rbac_service.dart';
import 'settings_service.dart';

/// نشست کاربر پس از ورود موفق — مجوزهای مؤثر از قبل بارگذاری شده‌اند.
class UserSession {
  const UserSession({
    required this.userId,
    required this.username,
    required this.displayName,
    required this.permissions,
  });

  final int userId;
  final String username;
  final String displayName;
  final PermissionMap permissions;

  /// بررسی مجوز روی همین نشست — بدون کوئری مجدد.
  bool can(String module, String action) =>
      RbacService.hasPermission(permissions, module, action);
}

/// سرویس احراز هویت — تنها مسیر منطقی اعتبارنامه‌ها.
class AuthService {
  AuthService(this._db, this._rbac, this._audit, this._settings);

  final AppDb _db;
  final RbacService _rbac;
  final AuditService _audit;
  final SettingsService _settings;

  /// حداقل طول رمز جدید — قاعده کافی برای اپ محلی؛ پیچیدگی اجباری نداریم
  /// (تجربه کاربری) ولی کوتاه‌تر از این پذیرفته نمی‌شود.
  static const int kMinPasswordLength = 6;

  /// بررسی رمز در برابر hash ذخیره‌شده — hash بدشکل همیشه false.
  static bool verifyPassword(String password, String stored) {
    final parts = stored.split(r'$');
    if (parts.length != 4 || parts[0] != 'sha256') return false;
    final iterations = int.tryParse(parts[1]);
    if (iterations == null || iterations < 1) return false;
    final salt = parts[2];
    final expected = parts[3];
    var digest = crypto.sha256.convert(utf8.encode('${salt}_$password'));
    for (var i = 1; i < iterations; i++) {
      digest = crypto.sha256.convert(digest.bytes);
    }
    return _constantTimeEquals(digest.toString(), expected);
  }

  /// مقایسه زمان‌ثابت دو رشته — برای مقایسه hashها تا حمله زمان‌سنجی
  /// (timing attack) در جریان verify ممکن نشود.
  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// خطای اعتبارسنجی رمز جدید؛ معتبر → null.
  static String? newPasswordError(String password) {
    if (password.length < kMinPasswordLength) {
      return 'رمز عبور حداقل $kMinPasswordLength نویسه است';
    }
    return null;
  }

  /// ساخت کاربر با رمز خام — اعتبارسنجی + hash + واگذاری به RBAC.
  Future<Result<UserInfo>> createUserWithPassword({
    required String username,
    required String displayName,
    required String password,
    required List<int> roleIds,
    int? actorId,
  }) async {
    final err = newPasswordError(password);
    if (err != null) {
      return Result.failure(AppError.validation(err, details: {'field': 'password'}));
    }
    return _rbac.createUser(
      username: username,
      displayName: displayName,
      passwordHash: hashPassword(password),
      roleIds: roleIds,
      actorId: actorId,
    );
  }

  /// ورود کاربر.
  ///
  /// موفق → نشست با مجوزهای مؤثر + ثبت lastLogin + رخداد audit «login».
  /// ناموفق → پیام عمومی/غیرفعال + رخداد audit «login_failed».
  Future<Result<UserSession>> login(String username, String password) {
    return tryRunAsync(() async {
      final uname = username.trim();
      final user = await (_db.select(_db.users)
            ..where((t) => t.username.equals(uname)))
          .getSingleOrNull();
      final ok = user != null && verifyPassword(password, user.passwordHash);
      if (user == null || !ok) {
        await _audit.record(
          action: AuditActions.loginFailed,
          entity: 'auth',
          after: {'username': uname},
        );
        throw AppException(AppError.invalidCredentials());
      }
      if (!user.isActive) {
        await _audit.record(
          userId: user.id,
          action: AuditActions.loginFailed,
          entity: 'auth',
          entityId: user.id,
          after: {'username': uname, 'reason': 'inactive'},
        );
        throw AppException(AppError.userInactive());
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      await (_db.update(_db.users)..where((t) => t.id.equals(user.id))).write(
        UsersCompanion(lastLogin: Value(now), updatedAt: Value(now)),
      );
      final perms = await _rbac.effectivePermissions(user.id);
      final map = perms.getOrThrow();
      await _audit.record(
        userId: user.id,
        action: AuditActions.login,
        entity: 'auth',
        entityId: user.id,
        after: {'username': user.username},
      );
      return UserSession(
        userId: user.id,
        username: user.username,
        displayName: user.displayName,
        permissions: map,
      );
    }, context: 'login');
  }

  /// خروج کاربر — نشست سمت کلاینت حذف می‌شود؛ اینجا فقط رخداد ثبت می‌شود.
  Future<void> logout(UserSession session) {
    return _audit.record(
      userId: session.userId,
      action: AuditActions.logout,
      entity: 'auth',
      entityId: session.userId,
    );
  }

  /// تغییر رمز توسط خود کاربر — رمز فعلی باید درست باشد.
  Future<Result<void>> changePassword({
    required int userId,
    required String currentPassword,
    required String newPassword,
  }) =>
      tryRunAsync<void>(() async {
        final user = await _userRow(userId);
        if (!verifyPassword(currentPassword, user.passwordHash)) {
          throw AppException(AppError.invalidCredentials());
        }
        final err = newPasswordError(newPassword);
        if (err != null) {
          throw AppException(AppError.validation(err, details: {'field': 'password'}));
        }
        await _applyNewPassword(user, newPassword);
        await _audit.record(
          userId: userId,
          action: AuditActions.passwordChanged,
          entity: 'user',
          entityId: userId,
        );
      });

  /// بازنشانی رمز توسط مدیر (عملیات‌گر = [actorId]) — بدون نیاز به رمز فعلی.
  Future<Result<void>> resetPassword({
    required int actorId,
    required int userId,
    required String newPassword,
  }) =>
      tryRunAsync<void>(() async {
        final user = await _userRow(userId);
        final err = newPasswordError(newPassword);
        if (err != null) {
          throw AppException(AppError.validation(err, details: {'field': 'password'}));
        }
        await _applyNewPassword(user, newPassword);
        await _audit.record(
          userId: actorId,
          action: AuditActions.passwordReset,
          entity: 'user',
          entityId: userId,
          after: {'target': user.username},
        );
      });

  /// نوشتن hash جدید + پاک‌کردن فلگ تغییر رمز اولیه برای مدیر پایه.
  Future<void> _applyNewPassword(User user, String newPassword) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (_db.update(_db.users)..where((t) => t.id.equals(user.id))).write(
      UsersCompanion(
        passwordHash: Value(hashPassword(newPassword)),
        updatedAt: Value(now),
      ),
    );
    if (user.username == kAdminUsername) {
      await _settings.setBool(
        'security',
        'admin_must_change_password',
        false,
        updatedBy: user.id,
      );
    }
  }

  Future<User> _userRow(int userId) async {
    final row = await (_db.select(_db.users)
          ..where((t) => t.id.equals(userId)))
        .getSingleOrNull();
    if (row == null) {
      throw AppException(AppError.notFound('کاربر', userId));
    }
    return row;
  }
}
