// سرویس RBAC — کاربر/نقش/دسترسی — تسک T15
// طبق docs/ARCHITECTURE_DESIGN.md §۳ و جدول‌های users/roles/user_roles §۴.۱.
//
// قواعد مدل مجوز:
// * JSON نقش‌ها دانه‌ای است: [{"module":"sales","actions":["view","create"]}]
// * ماژول/اقدام فقط از کاتالوگ Seed مجازند (kAllModules/kAllActions)؛
//   هر مقدار ناشناخته در نوشتن و خواندن خطای اعتبارسنجی می‌دهد.
// * مجوز مؤثر کاربر = اجتماع مجوز همه نقش‌های «فعال» او — بدون wildcard؛
//   فقط دسترسی صریح مجاز است (شفاف و قابل حسابرسی).
// * حذف فیزیکی کاربر/نقش انجام نمی‌شود (FK ها RESTRICT هستند)؛ مسیر حذف
//   منطقی = غیرفعال‌سازی. قواعد ضد قفل‌شدگی:
//   - کاربر پایه «admin» و نقش پایه «مدیر» قابل غیرفعال‌سازی نیستند؛
//   - سلب نقش «مدیر» از کاربر «admin» ممنوع است.
// * هر عملیات حساس در Audit ثبت می‌شود (عملیات‌گر = userId فیلد audit).
library;

import 'dart:convert';

import 'package:drift/drift.dart';

import '../core/result/result.dart';
import '../db/app_db.dart';
import '../db/seeds/default_entities.dart'
    show buildPermissionsJson, kAdminUsername, kAllActions, kAllModules;
import 'audit_service.dart';

/// نقشه مجوزهای مؤثر: ماژول → مجموعه اقدام‌های مجاز.
typedef PermissionMap = Map<String, Set<String>>;

/// خلاصه نقش برای UI و سرویس‌ها.
class RoleInfo {
  const RoleInfo({
    required this.id,
    required this.nameFa,
    required this.isActive,
    required this.permissions,
    required this.permissionsJson,
  });

  final int id;
  final String nameFa;
  final bool isActive;
  final PermissionMap permissions;
  final String permissionsJson;
}

/// خلاصه کاربر برای UI و سرویس‌ها.
class UserInfo {
  const UserInfo({
    required this.id,
    required this.username,
    required this.displayName,
    required this.isActive,
    required this.roleIds,
    this.lastLogin,
  });

  final int id;
  final String username;
  final String displayName;
  final bool isActive;
  final DateTime? lastLogin;
  final List<int> roleIds;
}

/// نام نقش پایه سیستم — با Seed (default_entities) هم‌تراز است.
const String kBaseAdminRoleName = 'مدیر';

class RbacService {
  RbacService(this._db, this._audit);

  final AppDb _db;
  final AuditService _audit;

  // ---------- پارس/کدگذاری مجوزها ----------

  /// پارس JSON مجوزها با اعتبارسنجی کامل کاتالوگ — همه خطاها یکجا در
  /// یک AppError.validation با پیام فارسی جمع می‌شود.
  static Result<PermissionMap> parsePermissions(String json) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException {
      return Result.failure(AppError.validation('قالب JSON مجوزها نامعتبر است'));
    }
    if (decoded is! List) {
      return Result.failure(
        AppError.validation('مجوزها باید آرایه‌ای از ردیف‌ها باشند'),
      );
    }
    final v = Validation();
    final map = <String, Set<String>>{};
    for (final item in decoded) {
      if (item is! Map) {
        v.require(false, 'permissions', 'هر ردیف مجوز باید آبجکت باشد');
        continue;
      }
      final module = item['module'] as String?;
      final actions = (item['actions'] as List?)?.cast<Object>();
      v.requireText(module, 'module', 'نام ماژول');
      if (module != null && !kAllModules.contains(module)) {
        v.require(false, 'module',
            'ماژول «$module» شناخته‌شده نیست؛ ماژول‌های مجاز: ${kAllModules.join('، ')}');
      }
      if (actions == null || actions.isEmpty) {
        v.require(false, 'actions',
            'ماژول «${module ?? '?'}» حداقل یک اقدام لازم دارد');
      } else {
        for (final a in actions) {
          if (!kAllActions.contains(a)) {
            v.require(false, 'actions',
                'اقدام «$a» شناخته‌شده نیست؛ اقدام‌های مجاز: ${kAllActions.join('، ')}');
          }
        }
      }
      if (module != null && actions != null) {
        final bucket = map.putIfAbsent(module, () => <String>{});
        bucket.addAll(actions.whereType<String>());
      }
    }
    if (v.hasErrors) {
      return Result.failure(v.toError());
    }
    return Result.success(map);
  }

  /// کدگذاری مجوزها به فرم JSON پایدار Seed (برای ذخیره/مقایسه تست).
  static String encodePermissions(PermissionMap perms) =>
      buildPermissionsJson({
        for (final e in perms.entries) e.key: e.value.toList(),
      });

  /// بررسی صریح مجوز — بدون wildcard؛ فقط دسترسی صریح مجاز است.
  static bool hasPermission(PermissionMap perms, String module, String action) =>
      perms[module]?.contains(action) ?? false;

  // ---------- نقش‌ها ----------

  /// فهرست نقش‌ها (پیش‌فرض: فقط فعال‌ها).
  Future<Result<List<RoleInfo>>> listRoles({bool includeInactive = false}) =>
      tryRunAsync(() async {
        final query = _db.select(_db.roles);
        if (!includeInactive) {
          query.where((t) => t.isActive.equals(true));
        }
        query.orderBy([(t) => OrderingTerm.asc(t.id)]);
        final rows = await query.get();
        final result = <RoleInfo>[];
        for (final r in rows) {
          final parsed = parsePermissions(r.permissions);
          final perms = parsed.getOrThrow();
          result.add(RoleInfo(
            id: r.id,
            nameFa: r.nameFa,
            isActive: r.isActive,
            permissions: perms,
            permissionsJson: r.permissions,
          ));
        }
        return result;
      });

  /// ساخت نقش جدید با اعتبارسنجی کاتالوگ مجوز.
  Future<Result<RoleInfo>> createRole(
    String nameFa,
    Map<String, List<String>> moduleActions, {
    int? actorId,
  }) =>
      tryRunAsync(() async {
        final perms = _validateModuleActions(moduleActions);
        final json = encodePermissions(perms);
        final id = await _db.into(_db.roles).insert(
              RolesCompanion.insert(
                nameFa: nameFa.trim(),
                permissions: json,
              ),
            );
        await _audit.record(
          userId: actorId,
          action: AuditActions.create,
          entity: 'role',
          entityId: id,
          after: {'name_fa': nameFa.trim(), 'permissions': json},
        );
        return RoleInfo(
          id: id,
          nameFa: nameFa.trim(),
          isActive: true,
          permissions: perms,
          permissionsJson: json,
        );
      });

  /// به‌روزرسانی مجوزهای نقش.
  Future<Result<void>> updateRolePermissions(
    int roleId,
    Map<String, List<String>> moduleActions, {
    int? actorId,
  }) =>
      tryRunAsync<void>(() async {
        final role = await _roleRow(roleId);
        final perms = _validateModuleActions(moduleActions);
        final json = encodePermissions(perms);
        await (_db.update(_db.roles)..where((t) => t.id.equals(roleId))).write(
          RolesCompanion(
            permissions: Value(json),
            updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
          ),
        );
        await _audit.record(
          userId: actorId,
          action: AuditActions.update,
          entity: 'role',
          entityId: roleId,
          before: {'permissions': role.permissions},
          after: {'permissions': json},
        );
      });

  /// فعال/غیرفعال‌سازی نقش — نقش پایه «مدیر» محافظت می‌شود.
  Future<Result<void>> setRoleActive(int roleId, bool active,
          {int? actorId}) =>
      tryRunAsync<void>(() async {
        final role = await _roleRow(roleId);
        if (!active && role.nameFa == kBaseAdminRoleName) {
          throw AppException(AppError.invalidState(
            'نقش «$kBaseAdminRoleName» نقش پایه سیستم است و قابل '
            'غیرفعال‌سازی نیست',
          ));
        }
        await (_db.update(_db.roles)..where((t) => t.id.equals(roleId))).write(
          RolesCompanion(
            isActive: Value(active),
            updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
          ),
        );
        await _audit.record(
          userId: actorId,
          action: AuditActions.update,
          entity: 'role',
          entityId: roleId,
          before: {'is_active': role.isActive},
          after: {'is_active': active},
        );
      });

  // ---------- کاربران ----------

  /// ساخت کاربر — رمز باید از قبل hash شده باشد (hashing مسؤولیت
  /// AuthService است تا منطق اعتبارنامه یکجا بماند).
  Future<Result<UserInfo>> createUser({
    required String username,
    required String displayName,
    required String passwordHash,
    required List<int> roleIds,
    int? actorId,
  }) =>
      tryRunAsync(() async {
        final uname = username.trim();
        final v = Validation()
          ..require(
            uname.length >= 3 && !uname.contains(' '),
            'username',
            'نام کاربری حداقل ۳ نویسه و بدون فاصله است',
          )
          ..requireText(displayName, 'display_name', 'نام نمایشی');
        if (v.hasErrors) {
          throw AppException(v.toError());
        }
        // نقش‌ها باید موجود باشند — فهرست نقص با پیام فارسی روشن.
        final wanted = roleIds.toSet().toList();
        final roles = wanted.isEmpty
            ? <Role>[]
            : await (_db.select(_db.roles)
                ..where((t) => t.id.isIn(wanted)))
              .get();
        final found = roles.map((r) => r.id).toSet();
        final missing = wanted.where((id) => !found.contains(id)).toList();
        if (missing.isNotEmpty) {
          throw AppException(AppError.notFound('نقش', missing.join(', ')));
        }
        // پیام فارسی یکتایی بهتر از خطای خام UNIQUE.
        final dup = await (_db.select(_db.users)
              ..where((t) => t.username.equals(uname)))
            .getSingleOrNull();
        if (dup != null) {
          throw AppException(AppError.duplicate('کاربر', uname));
        }
        final id = await _db.into(_db.users).insert(
              UsersCompanion.insert(
                username: uname,
                displayName: displayName.trim(),
                passwordHash: passwordHash,
              ),
            );
        for (final roleId in wanted) {
          await _db.into(_db.userRoles).insert(
                UserRolesCompanion.insert(userId: id, roleId: roleId),
              );
        }
        await _audit.record(
          userId: actorId,
          action: AuditActions.create,
          entity: 'user',
          entityId: id,
          after: {'username': uname, 'roles': wanted},
        );
        return UserInfo(
          id: id,
          username: uname,
          displayName: displayName.trim(),
          isActive: true,
          roleIds: wanted,
        );
      });

  /// فهرست کاربران با نقش‌هایشان.
  Future<Result<List<UserInfo>>> listUsers({bool includeInactive = false}) =>
      tryRunAsync(() async {
        final query = _db.select(_db.users);
        if (!includeInactive) {
          query.where((t) => t.isActive.equals(true));
        }
        query.orderBy([(t) => OrderingTerm.asc(t.id)]);
        final users = await query.get();
        final links = await _db.select(_db.userRoles).get();
        final rolesByUser = <int, List<int>>{};
        for (final l in links) {
          rolesByUser.putIfAbsent(l.userId, () => []).add(l.roleId);
        }
        return [
          for (final u in users)
            UserInfo(
              id: u.id,
              username: u.username,
              displayName: u.displayName,
              isActive: u.isActive,
              lastLogin: u.lastLogin == null
                  ? null
                  : DateTime.fromMillisecondsSinceEpoch(u.lastLogin!),
              roleIds: rolesByUser[u.id] ?? const [],
            ),
        ];
      });

  /// فعال/غیرفعال‌سازی کاربر — کاربر پایه «admin» محافظت می‌شود.
  Future<Result<void>> setUserActive(int userId, bool active,
          {int? actorId}) =>
      tryRunAsync<void>(() async {
        final user = await _userRow(userId);
        if (!active && user.username == kAdminUsername) {
          throw AppException(AppError.invalidState(
            'کاربر پایه «$kAdminUsername» قابل غیرفعال‌سازی نیست — '
            'برای کنترل دسترسی، نقش‌های او را محدود کنید',
          ));
        }
        await (_db.update(_db.users)..where((t) => t.id.equals(userId))).write(
          UsersCompanion(
            isActive: Value(active),
            updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
          ),
        );
        await _audit.record(
          userId: actorId,
          action: AuditActions.update,
          entity: 'user',
          entityId: userId,
          before: {'is_active': user.isActive},
          after: {'is_active': active},
        );
      });

  // ---------- اتصال نقش ----------

  /// اتصال نقش به کاربر (تکراری → خطای duplicate).
  Future<Result<void>> assignRole(int userId, int roleId,
          {int? actorId}) =>
      tryRunAsync<void>(() async {
        await _userRow(userId);
        await _roleRow(roleId);
        final existing = await (_db.select(_db.userRoles)
              ..where((t) =>
                  t.userId.equals(userId) & t.roleId.equals(roleId)))
            .getSingleOrNull();
        if (existing != null) {
          throw AppException(AppError.duplicate(
            'اتصال نقش',
            'کاربر #$userId / نقش #$roleId',
          ));
        }
        await _db.into(_db.userRoles).insert(
              UserRolesCompanion.insert(userId: userId, roleId: roleId),
            );
        await _audit.record(
          userId: actorId,
          action: AuditActions.roleAssigned,
          entity: 'user',
          entityId: userId,
          after: {'role_id': roleId},
        );
      });

  /// سلب نقش از کاربر — سلب نقش «مدیر» از کاربر پایه «admin» ممنوع است.
  Future<Result<void>> revokeRole(int userId, int roleId,
          {int? actorId}) =>
      tryRunAsync<void>(() async {
        final user = await _userRow(userId);
        final role = await _roleRow(roleId);
        if (user.username == kAdminUsername &&
            role.nameFa == kBaseAdminRoleName) {
          throw AppException(AppError.invalidState(
            'سلب نقش «$kBaseAdminRoleName» از کاربر پایه '
            '«$kAdminUsername» ممنوع است',
          ));
        }
        final existing = await (_db.select(_db.userRoles)
              ..where(
                  (t) => t.userId.equals(userId) & t.roleId.equals(roleId)))
            .getSingleOrNull();
        if (existing == null) {
          throw AppException(AppError.notFound(
            'اتصال نقش',
            'کاربر #$userId / نقش #$roleId',
          ));
        }
        await (_db.delete(_db.userRoles)
              ..where(
                  (t) => t.userId.equals(userId) & t.roleId.equals(roleId)))
            .go();
        await _audit.record(
          userId: actorId,
          action: AuditActions.roleRevoked,
          entity: 'user',
          entityId: userId,
          before: {'role_id': roleId},
        );
      });

  // ---------- مجوزهای مؤثر ----------

  /// مجوز مؤثر کاربر = اجتماع مجوز نقش‌های فعال او.
  /// کاربر بدون نقش → نقشه خالی (ورود آزاد است؛ انجام هیچ کاری مجاز نیست).
  Future<Result<PermissionMap>> effectivePermissions(int userId) =>
      tryRunAsync(() async {
        // کاربر باید موجود باشد (ناموجود → notFound).
        await _userRow(userId);
        final links = await (_db.select(_db.userRoles)
              ..where((t) => t.userId.equals(userId)))
            .get();
        final roleIds = links.map((l) => l.roleId).toSet();
        final roles = roleIds.isEmpty
            ? <Role>[]
            : await (_db.select(_db.roles)
                ..where((t) => t.id.isIn(roleIds) & t.isActive.equals(true)))
              .get();
        final merged = <String, Set<String>>{};
        for (final role in roles) {
          final parsed = parsePermissions(role.permissions);
          if (parsed.isFailure) {
            throw AppException(AppError.validation(
              'نقش «${role.nameFa}» داده مجوز نامعتبر دارد — '
              '${parsed.errorOrNull!.message}',
            ));
          }
          for (final e in parsed.valueOrNull!.entries) {
            final bucket = merged.putIfAbsent(e.key, () => <String>{});
            bucket.addAll(e.value);
          }
        }
        return merged;
      }, context: 'effectivePermissions');

  /// بررسی سریع مجوز کاربر — کاربر ناموجود/غیرفعال همیشه false است.
  Future<bool> userCan(int userId, String module, String action) async {
    try {
      final user = await _userRow(userId);
      if (!user.isActive) return false;
      final perms = await effectivePermissions(userId);
      return perms.isSuccess &&
          hasPermission(perms.valueOrNull!, module, action);
    } on AppException {
      return false; // کاربر ناموجود
    }
  }

  // ---------- دستیارهای داخلی ----------

  /// اعتبارسنجی نقشه ماژول/اقدام در برابر کاتالوگ Seed — خطاها یکجا.
  PermissionMap _validateModuleActions(
    Map<String, List<String>> moduleActions,
  ) {
    final v = Validation();
    v.require(moduleActions.isNotEmpty, 'permissions',
        'نقش باید حداقل یک ماژول داشته باشد');
    final map = <String, Set<String>>{};
    moduleActions.forEach((module, actions) {
      if (!kAllModules.contains(module)) {
        v.require(false, 'module',
            'ماژول «$module» شناخته‌شده نیست؛ ماژول‌های مجاز: ${kAllModules.join('، ')}');
        return;
      }
      if (actions.isEmpty) {
        v.require(false, 'actions',
            'ماژول «$module» حداقل یک اقدام لازم دارد');
        return;
      }
      for (final a in actions) {
        if (!kAllActions.contains(a)) {
          v.require(false, 'actions',
              'اقدام «$a» شناخته‌شده نیست؛ اقدام‌های مجاز: ${kAllActions.join('، ')}');
        }
      }
      map[module] = actions.toSet();
    });
    if (v.hasErrors) {
      throw AppException(v.toError());
    }
    return map;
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

  Future<Role> _roleRow(int roleId) async {
    final row = await (_db.select(_db.roles)
          ..where((t) => t.id.equals(roleId)))
        .getSingleOrNull();
    if (row == null) {
      throw AppException(AppError.notFound('نقش', roleId));
    }
    return row;
  }
}
