// تست سرویس احراز هویت — تسک T15
// پوشش: verify فرمت hash Seed، ورود موفق/ناموفق با ثبت lastLogin و رخداد
// Audit، کاربر غیرفعال، تغییر رمز (خودکار + پاک‌کردن فلگ تغییر رمز اولیه
// مدیر)، بازنشانی رمز توسط مدیر و ساخت کاربر با رمز.
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabinoo/db/app_db.dart';
import 'package:hesabinoo/db/seeds/default_entities.dart'
    show kAdminUsername;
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
  });

  tearDown(() => db.close());

  group('verifyPassword', () {
    test('رمز درست/نادرست روی hash Seed مدیر', () async {
      final admin = await (db.select(db.users)
            ..where((t) => t.username.equals(kAdminUsername)))
          .getSingle();

      expect(AuthService.verifyPassword('admin123', admin.passwordHash),
          isTrue);
      expect(AuthService.verifyPassword('wrong', admin.passwordHash),
          isFalse);
      // hash بدشکل همیشه false — هرگز استثنا نمی‌دهد.
      expect(AuthService.verifyPassword('admin123', 'garbage'), isFalse);
      expect(AuthService.verifyPassword('admin123', ''), isFalse);
    });
  });

  group('ورود', () {
    test('ورود موفق مدیر — نشست، lastLogin و رخداد login', () async {
      final res = await auth.login(kAdminUsername, 'admin123');
      final session = res.getOrThrow();
      expect(session.userId, adminId);
      expect(session.can('sales', 'create'), isTrue);
      expect(session.can('settings', 'delete'), isTrue);
      expect(session.can('sales', 'fly'), isFalse);

      final admin = await (db.select(db.users)
            ..where((t) => t.id.equals(adminId)))
          .getSingle();
      expect(admin.lastLogin, isNotNull);

      final rows = await audit.query(
        AuditQuery(action: AuditActions.login, entity: 'auth'),
      );
      expect(rows.length, 1);
      expect(rows.single.userId, adminId);
    });

    test('ورود با رمز غلط → invalid_credentials + رخداد login_failed',
        () async {
      final res = await auth.login(kAdminUsername, 'nope');
      expect(res.isFailure, isTrue);
      expect(res.errorOrNull!.code, 'invalid_credentials');

      final rows = await audit.query(AuditQuery(action: AuditActions.loginFailed));
      expect(rows.length, 1);
      expect(rows.single.userId, isNull);
      expect((rows.single.after ?? const {})['username'], kAdminUsername);
    });

    test('ورود کاربر ناموجود → همان پیام عمومی invalid_credentials',
        () async {
      final res = await auth.login('ghost', 'anything1');
      expect(res.isFailure, isTrue);
      expect(res.errorOrNull!.code, 'invalid_credentials');
    });

    test('ورود کاربر غیرفعال → user_inactive', () async {
      final user = (await auth.createUserWithPassword(
        username: 'emp2',
        displayName: 'کارمند دو',
        password: 'pass12',
        roleIds: const [],
      ))
          .getOrThrow();
      await rbac.setUserActive(user.id, false, actorId: adminId).getOrThrow();

      final res = await auth.login('emp2', 'pass12');
      expect(res.isFailure, isTrue);
      expect(res.errorOrNull!.code, 'user_inactive');
    });
  });

  group('تغییر رمز', () {
    test('رمز فعلی نادرست → invalid_credentials', () async {
      final res = await auth.changePassword(
        userId: adminId,
        currentPassword: 'wrongpw',
        newPassword: 'newSecret7',
      );
      expect(res.errorOrNull!.code, 'invalid_credentials');
    });

    test('رمز جدید کوتاه → validation', () async {
      final res = await auth.changePassword(
        userId: adminId,
        currentPassword: 'admin123',
        newPassword: 'a1',
      );
      expect(res.errorOrNull!.code, 'validation');
    });

    test('تغییر موفق — ورود با رمز جدید و رد رمز قدیمی + پاک‌شدن فلگ',
        () async {
      // فلگ تغییر رمز اولیه مدیر طبق Seed روشن است.
      expect(
        await settings.getBool('security', 'admin_must_change_password'),
        isTrue,
      );

      await auth
          .changePassword(
            userId: adminId,
            currentPassword: 'admin123',
            newPassword: 'newSecret7',
          )
          .getOrThrow();

      expect(
        await settings.getBool('security', 'admin_must_change_password'),
        isFalse,
      );

      final withNew = await auth.login(kAdminUsername, 'newSecret7');
      expect(withNew.isSuccess, isTrue);

      final withOld = await auth.login(kAdminUsername, 'admin123');
      expect(withOld.errorOrNull!.code, 'invalid_credentials');

      final rows = await audit.query(
        AuditQuery(action: AuditActions.passwordChanged, entity: 'user'),
      );
      expect(rows.length, 1);
    });

    test('کاربر عادی تغییر رمز — فلگ مدیر دست‌نخورده می‌ماند', () async {
      final user = (await auth.createUserWithPassword(
        username: 'emp3',
        displayName: 'کارمند سه',
        password: 'pass12',
        roleIds: const [],
      ))
          .getOrThrow();

      await auth
          .changePassword(
            userId: user.id,
            currentPassword: 'pass12',
            newPassword: 'pass34',
          )
          .getOrThrow();

      expect(
        await settings.getBool('security', 'admin_must_change_password'),
        isTrue,
      );
    });
  });

  group('بازنشانی رمز توسط مدیر', () {
    test('ورود با رمز جدید + رخداد password_reset', () async {
      final roles = (await rbac.listRoles()).getOrThrow();
      final seller = roles.firstWhere((r) => r.nameFa == 'فروشنده');

      final user = (await auth.createUserWithPassword(
        username: 'emp6',
        displayName: 'کارمند شش',
        password: 'pass12',
        roleIds: [seller.id],
      ))
          .getOrThrow();

      await auth
          .resetPassword(
            actorId: adminId,
            userId: user.id,
            newPassword: 'reset99',
          )
          .getOrThrow();

      final withNew = await auth.login('emp6', 'reset99');
      expect(withNew.isSuccess, isTrue);
      expect(withNew.getOrThrow().can('sales', 'create'), isTrue);

      final rows = await audit.query(
        AuditQuery(action: AuditActions.passwordReset, entity: 'user'),
      );
      expect(rows.length, 1);
      expect(rows.single.userId, adminId);
      expect(rows.single.entityId, user.id);
      expect((rows.single.after ?? const {})['target'], 'emp6');
    });

    test('رمز جدید کوتاه → validation', () async {
      final res = await auth.resetPassword(
        actorId: adminId,
        userId: adminId,
        newPassword: 'a1',
      );
      expect(res.errorOrNull!.code, 'validation');
    });
  });

  group('خروج', () {
    test('logout رخداد audit ثبت می‌کند', () async {
      final session =
          (await auth.login(kAdminUsername, 'admin123')).getOrThrow();
      await auth.logout(session);

      final rows = await audit.query(
        AuditQuery(action: AuditActions.logout, entity: 'auth'),
      );
      expect(rows.length, 1);
      expect(rows.single.userId, adminId);
    });
  });

  group('ساخت کاربر با رمز', () {
    test('hash فرمت درست و verifyPassword برقرار است', () async {
      final res = await auth.createUserWithPassword(
        username: 'emp4',
        displayName: 'کارمند چهار',
        password: 'pass12',
        roleIds: const [],
      );
      final user = res.getOrThrow();

      final row = await (db.select(db.users)
            ..where((t) => t.id.equals(user.id)))
          .getSingle();
      expect(row.passwordHash.startsWith('sha256\$'), isTrue);
      expect(AuthService.verifyPassword('pass12', row.passwordHash), isTrue);
    });

    test('رمز کوتاه → validation بدون ساخت کاربر', () async {
      final res = await auth.createUserWithPassword(
        username: 'emp5',
        displayName: 'کارمند پنج',
        password: 'a1',
        roleIds: const [],
      );
      expect(res.errorOrNull!.code, 'validation');
      final users = (await rbac.listUsers(includeInactive: true)).getOrThrow();
      expect(users.where((u) => u.username == 'emp5'), isEmpty);
    });
  });
}
