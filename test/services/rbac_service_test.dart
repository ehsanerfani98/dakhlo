// تست سرویس RBAC — تسک T15
// پوشش: نقش‌های Seed، پارس/اعتبارسنجی JSON مجوزها، ساخت و ویرایش نقش،
// مجوز مؤثر (اجتماع نقش‌های فعال)، userCan، قواعد ضد قفل‌شدگی،
// اتصال/سلب نقش و خطاهای یکتایی/ناموجود.
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabinoo/db/app_db.dart';
import 'package:hesabinoo/db/seeds/default_entities.dart'
    show kAdminUsername, kAllActions, kAllModules;
import 'package:hesabinoo/services/audit_service.dart';
import 'package:hesabinoo/services/auth_service.dart';
import 'package:hesabinoo/services/rbac_service.dart';
import 'package:hesabinoo/services/settings_service.dart';

void main() {
  late AppDb db;
  late SettingsService settings;
  late AuditService audit;
  late RbacService rbac;
  late AuthService auth;
  late int adminId;
  late int adminRoleId;

  setUp(() async {
    db = AppDb.forTesting(NativeDatabase.memory(), seedOnCreate: true);
    settings = SettingsService(db);
    audit = AuditService(db, settings);
    rbac = RbacService(db, audit);
    auth = AuthService(db, rbac, audit, settings);
    final admin = await (db.select(db.users)
          ..where((t) => t.username.equals(kAdminUsername)))
        .getSingle();
    adminId = admin.id;
    final role = await (db.select(db.roles)
          ..where((t) => t.nameFa.equals(kBaseAdminRoleName)))
        .getSingle();
    adminRoleId = role.id;
  });

  tearDown(() => db.close());

  Future<UserInfo> newUser(
    String username, {
    List<int> roleIds = const [],
  }) async {
    return (await auth.createUserWithPassword(
      username: username,
      displayName: 'کاربر $username',
      password: 'secret1',
      roleIds: roleIds,
      actorId: adminId,
    ))
        .getOrThrow();
  }

  group('نقش‌های Seed و پارس مجوزها', () {
    test('چهار نقش پیش‌فرض Seed موجود است', () async {
      final roles = (await rbac.listRoles()).getOrThrow();
      expect(roles.map((r) => r.nameFa).toSet(),
          {'مدیر', 'حسابدار', 'انباردار', 'فروشنده'});
    });

    test('مجوزهای مدیر همه ماژول‌ها با همه اقدام‌ها را پوشش می‌دهد',
        () async {
      final roles = (await rbac.listRoles()).getOrThrow();
      final admin = roles.firstWhere((r) => r.nameFa == kBaseAdminRoleName);
      expect(admin.permissions.keys.toSet(), kAllModules.toSet());
      for (final m in kAllModules) {
        expect(admin.permissions[m]!.toSet(), kAllActions.toSet());
      }
    });

    test('parsePermissions — ماژول ناشناخته → validation', () {
      final res = RbacService.parsePermissions(
        '[{"module":"hacker","actions":["view"]}]',
      );
      expect(res.isFailure, isTrue);
      expect(res.errorOrNull!.code, 'validation');
      expect(res.errorOrNull!.message, contains('hacker'));
    });

    test('parsePermissions — اقدام ناشناخته → validation', () {
      final res = RbacService.parsePermissions(
        '[{"module":"sales","actions":["fly"]}]',
      );
      expect(res.isFailure, isTrue);
      expect(res.errorOrNull!.message, contains('fly'));
    });

    test('parsePermissions — JSON خراب و قالب نادرست → validation', () {
      expect(RbacService.parsePermissions('{not json').isFailure, isTrue);
      expect(RbacService.parsePermissions('{"module":1}').isFailure, isTrue);
    });

    test('parsePermissions/encodePermissions رفت و برگشت پایدار دارند',
        () {
      final json = RbacService.encodePermissions({
        'sales': {'view', 'create'},
        'parties': {'view'},
      });
      final parsed = RbacService.parsePermissions(json);
      final perms = parsed.getOrThrow();
      expect(perms['sales']!.toSet(), {'view', 'create'});
      expect(perms['parties']!.toSet(), {'view'});
    });
  });

  group('مدیریت نقش', () {
    test('ساخت نقش جدید + اتصال به کاربر + رد اقدام خارج از مجوز',
        () async {
      final role = (await rbac.createRole(
        'حسابدار ارشد',
        {
          'accounting': ['view', 'create'],
        },
        actorId: adminId,
      ))
          .getOrThrow();
      expect(role.id, greaterThan(0));

      final user = await newUser('acc2', roleIds: [role.id]);
      expect(await rbac.userCan(user.id, 'accounting', 'view'), isTrue);
      expect(await rbac.userCan(user.id, 'accounting', 'delete'), isFalse);
      expect(await rbac.userCan(user.id, 'sales', 'view'), isFalse);
    });

    test('ساخت نقش با ماژول ناشناخته → failure', () async {
      final res = await rbac.createRole('نقش خراب', {
        'hacker': ['view'],
      });
      expect(res.isFailure, isTrue);
      expect(res.errorOrNull!.code, 'validation');
    });

    test('updateRolePermissions مجوزها را عوض می‌کند', () async {
      final role = (await rbac.createRole(
        'حسابدار ارشد',
        {
          'accounting': ['view', 'create'],
        },
      ))
          .getOrThrow();
      final user = await newUser('acc3', roleIds: [role.id]);
      expect(await rbac.userCan(user.id, 'accounting', 'delete'), isFalse);

      (await rbac.updateRolePermissions(
        role.id,
        {
          'accounting': kAllActions,
        },
        actorId: adminId,
      ))
          .getOrThrow();
      expect(await rbac.userCan(user.id, 'accounting', 'delete'), isTrue);
    });

    test('غیرفعال‌سازی نقش از مجوز مؤثر حذفش می‌کند', () async {
      final role = (await rbac.createRole(
        'انباردار دوم',
        {
          'warehouse': ['view'],
        },
      ))
          .getOrThrow();
      final user = await newUser('wh2', roleIds: [role.id]);
      expect(await rbac.userCan(user.id, 'warehouse', 'view'), isTrue);

      (await rbac.setRoleActive(role.id, false, actorId: adminId))
          .getOrThrow();
      expect(await rbac.userCan(user.id, 'warehouse', 'view'), isFalse);
    });

    test('غیرفعال‌سازی نقش پایه مدیر ممنوع است', () async {
      final res = await rbac.setRoleActive(adminRoleId, false);
      expect(res.isFailure, isTrue);
      expect(res.errorOrNull!.code, 'invalid_state');
    });

    test('رخداد ساخت نقش در Audit ثبت می‌شود', () async {
      await rbac.createRole(
        'نقش تست',
        {
          'reports': ['view'],
        },
        actorId: adminId,
      );
      final rows = await audit.query(
        AuditQuery(entity: 'role', action: AuditActions.create),
      );
      expect(rows.length, 1);
      expect(rows.single.userId, adminId);
    });
  });

  group('مدیریت کاربر', () {
    test('ساخت کاربر با hash درست و اتصال نقش‌ها', () async {
      final user = await newUser('acc4', roleIds: [adminRoleId]);
      expect(user.id, greaterThan(0));
      expect(user.isActive, isTrue);

      final row = await (db.select(db.users)
            ..where((t) => t.id.equals(user.id)))
          .getSingle();
      expect(row.passwordHash.startsWith('sha256\$'), isTrue);

      final users = (await rbac.listUsers()).getOrThrow();
      final info = users.firstWhere((x) => x.id == user.id);
      expect(info.roleIds, [adminRoleId]);
    });

    test('نام کاربری تکراری → duplicate', () async {
      await newUser('dup1');
      final res = await auth.createUserWithPassword(
        username: 'dup1',
        displayName: 'تکراری',
        password: 'secret1',
        roleIds: const [],
      );
      expect(res.isFailure, isTrue);
      expect(res.errorOrNull!.code, 'duplicate');
    });

    test('نام کاربری کوتاه یا فاصله‌دار → validation', () async {
      final short = await auth.createUserWithPassword(
        username: 'ab',
        displayName: 'کوتاه',
        password: 'secret1',
        roleIds: const [],
      );
      expect(short.errorOrNull!.code, 'validation');

      final spaced = await auth.createUserWithPassword(
        username: 'a b',
        displayName: 'فاصله‌دار',
        password: 'secret1',
        roleIds: const [],
      );
      expect(spaced.errorOrNull!.code, 'validation');
    });

    test('نقش ناموجود در ساخت کاربر → not_found', () async {
      final res = await auth.createUserWithPassword(
        username: 'ghost',
        displayName: 'بی‌نقش',
        password: 'secret1',
        roleIds: const [9999],
      );
      expect(res.errorOrNull!.code, 'not_found');
    });

    test('غیرفعال‌سازی کاربر admin ممنوع است؛ کاربر عادی آزاد است',
        () async {
      final res = await rbac.setUserActive(adminId, false);
      expect(res.isFailure, isTrue);
      expect(res.errorOrNull!.code, 'invalid_state');

      final user = await newUser('emp9');
      (await rbac.setUserActive(user.id, false, actorId: adminId))
          .getOrThrow();
      expect(await rbac.userCan(user.id, 'sales', 'view'), isFalse);
    });

    test('رخداد ساخت کاربر در Audit ثبت می‌شود', () async {
      await newUser('aud1');
      final rows = await audit.query(
        AuditQuery(entity: 'user', action: AuditActions.create),
      );
      expect(rows.length, 1);
      expect((rows.single.after ?? const {})['username'], 'aud1');
    });
  });

  group('اتصال و سلب نقش', () {
    test('assignRole تکراری → duplicate؛ revokeRole ناموجود → not_found',
        () async {
      final roleA = (await rbac.createRole(
        'نقش الف',
        {
          'sales': ['view'],
        },
      ))
          .getOrThrow();
      final user = await newUser('mix1', roleIds: [roleA.id]);

      final dup = await rbac.assignRole(user.id, roleA.id);
      expect(dup.isFailure, isTrue);
      expect(dup.errorOrNull!.code, 'duplicate');

      (await rbac.revokeRole(user.id, roleA.id, actorId: adminId))
          .getOrThrow();
      final again = await rbac.revokeRole(user.id, roleA.id);
      expect(again.errorOrNull!.code, 'not_found');
    });

    test('سلب نقش مدیر از کاربر admin ممنوع است', () async {
      final res = await rbac.revokeRole(adminId, adminRoleId);
      expect(res.isFailure, isTrue);
      expect(res.errorOrNull!.code, 'invalid_state');
    });

    test('رخداد اتصال/سلب نقش در Audit ثبت می‌شود', () async {
      final role = (await rbac.createRole(
        'نقش موقت',
        {
          'reports': ['view'],
        },
      ))
          .getOrThrow();
      final user = await newUser('mix2');
      (await rbac.assignRole(user.id, role.id, actorId: adminId))
          .getOrThrow();
      (await rbac.revokeRole(user.id, role.id, actorId: adminId))
          .getOrThrow();

      expect(
        (await audit.query(AuditQuery(action: AuditActions.roleAssigned)))
            .length,
        1,
      );
      expect(
        (await audit.query(AuditQuery(action: AuditActions.roleRevoked)))
            .length,
        1,
      );
    });
  });

  group('مجوز مؤثر', () {
    test('اجتماع اقدام‌های چند نقش', () async {
      final roleA = (await rbac.createRole(
        'نقش الف',
        {
          'sales': ['view'],
        },
      ))
          .getOrThrow();
      final roleB = (await rbac.createRole(
        'نقش ب',
        {
          'sales': ['view', 'create'],
          'parties': ['view'],
        },
      ))
          .getOrThrow();
      final user =
          await newUser('merged', roleIds: [roleA.id, roleB.id]);

      final perms = (await rbac.effectivePermissions(user.id)).getOrThrow();
      expect(perms['sales']!.toSet(), {'view', 'create'});
      expect(perms['parties']!.toSet(), {'view'});
    });

    test('کاربر بدون نقش → نقشه خالی؛ کاربر ناموجود → not_found', () async {
      final user = await newUser('noperm');
      expect(
        (await rbac.effectivePermissions(user.id)).getOrThrow(),
        isEmpty,
      );

      final missing = await rbac.effectivePermissions(9999);
      expect(missing.errorOrNull!.code, 'not_found');
    });

    test('userCan — کاربر ناموجود همیشه false', () async {
      expect(await rbac.userCan(9999, 'sales', 'view'), isFalse);
    });
  });
}
