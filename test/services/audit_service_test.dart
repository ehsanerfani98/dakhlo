// تست سرویس Audit Log — تسک T15
// پوشش: ثبت و رمزگشایی before/after، فیلترهای entity/entityId/userId/action،
// بازه زمانی، احترام به تنظیم security.audit_log_enabled و مرتب‌سازی پایدار
// recent (زمان نزولی + id برای رخدادهای هم‌زمان).
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabinoo/db/app_db.dart';
import 'package:hesabinoo/services/audit_service.dart';
import 'package:hesabinoo/services/settings_service.dart';

void main() {
  late AppDb db;
  late SettingsService settings;
  late AuditService audit;
  late int adminId;

  setUp(() async {
    db = AppDb.forTesting(NativeDatabase.memory(), seedOnCreate: true);
    settings = SettingsService(db);
    audit = AuditService(db, settings);
    final admin = await (db.select(db.users)
          ..where((t) => t.username.equals('admin')))
        .getSingle();
    adminId = admin.id;
  });

  tearDown(() => db.close());

  group('ثبت و خواندن', () {
    test('رخداد با فیلدهای کامل ثبت و رمزگشایی می‌شود', () async {
      final ok = await audit.record(
        userId: adminId,
        action: AuditActions.confirm,
        entity: 'document',
        entityId: 7,
        before: {'status': 'draft'},
        after: {'status': 'confirmed'},
      );
      expect(ok, isTrue);

      final rows = await audit.query(AuditQuery(entity: 'document'));
      expect(rows.length, 1);
      final e = rows.single;
      expect(e.userId, adminId);
      expect(e.action, 'confirm');
      expect(e.entity, 'document');
      expect(e.entityId, 7);
      expect(e.before!['status'], 'draft');
      expect(e.after!['status'], 'confirmed');
      expect(e.at.isBefore(DateTime.now().add(const Duration(seconds: 5))),
          isTrue);
    });

    test('رخداد بدون کاربر (userId null) مجاز است', () async {
      final ok = await audit.record(
        action: AuditActions.loginFailed,
        entity: 'auth',
        after: {'username': 'ghost'},
      );
      expect(ok, isTrue);
      final rows = await audit.query(AuditQuery(entity: 'auth'));
      expect(rows.single.userId, isNull);
    });
  });

  group('فیلترها', () {
    test('فیلتر entity + entityId', () async {
      await audit.record(
          userId: adminId, action: 'create', entity: 'product', entityId: 1);
      await audit.record(
          userId: adminId, action: 'update', entity: 'product', entityId: 2);
      await audit.record(
          userId: adminId, action: 'create', entity: 'party', entityId: 3);

      final hit =
          await audit.query(AuditQuery(entity: 'product', entityId: 2));
      expect(hit.length, 1);
      expect(hit.single.action, 'update');
    });

    test('فیلتر userId و action', () async {
      await audit.record(
          userId: adminId, action: 'create', entity: 'product', entityId: 1);
      await audit.record(
          userId: adminId, action: 'update', entity: 'product', entityId: 2);
      await audit.record(action: 'login_failed', entity: 'auth');

      expect((await audit.query(AuditQuery(userId: adminId))).length, 2);
      expect(
        (await audit.query(AuditQuery(action: 'login_failed'))).length,
        1,
      );
      expect((await audit.query(AuditQuery(action: 'create'))).length, 1);
    });

    test('بازه زمانی inclusive', () async {
      await audit.record(
          userId: adminId, action: 'confirm', entity: 'document', entityId: 7);

      final now = DateTime.now();
      final hit = await audit.query(AuditQuery(
        entity: 'document',
        from: now.subtract(const Duration(minutes: 1)),
        to: now.add(const Duration(minutes: 1)),
      ));
      expect(hit.length, 1);

      final miss = await audit.query(AuditQuery(
        entity: 'document',
        from: now.add(const Duration(seconds: 10)),
      ));
      expect(miss, isEmpty);
    });

    test('limit و offset صفحه‌بندی می‌کنند', () async {
      for (var i = 1; i <= 5; i++) {
        await audit.record(action: 'update', entity: 'product', entityId: i);
      }
      final page = await audit.query(AuditQuery(limit: 2, offset: 1));
      expect(page.length, 2);
      // مرتب نزولی: رکوردهای 4 و 3 (بر اساس at/id)
      expect(page.map((e) => e.entityId).toList(), [4, 3]);
    });
  });

  group('تنظیم روشن/خاموش', () {
    test('با تنظیم خاموش هیچ رکوردی نوشته نمی‌شود', () async {
      await settings.setBool('security', 'audit_log_enabled', false);

      final ok = await audit.record(action: 'create', entity: 'product');
      expect(ok, isFalse);
      expect(await audit.query(AuditQuery(entity: 'product')), isEmpty);
    });

    test('با روشن‌کردن دوباره ثبت از سر گرفته می‌شود', () async {
      await settings.setBool('security', 'audit_log_enabled', false);
      expect(await audit.record(action: 'create', entity: 'product'),
          isFalse);

      await settings.setBool('security', 'audit_log_enabled', true);
      expect(await audit.record(action: 'update', entity: 'product'),
          isTrue);
      expect((await audit.query(AuditQuery(entity: 'product'))).length, 1);
    });
  });

  group('recent', () {
    test('آخرین رخدادها مرتب نزولی با مرتب‌ساز پایدار', () async {
      for (var i = 1; i <= 5; i++) {
        await audit.record(action: 'update', entity: 'product', entityId: i);
      }
      final top = await audit.recent(limit: 3);
      expect(top.map((e) => e.entityId).toList(), [5, 4, 3]);

      final all = await audit.recent();
      expect(all.length, 5);
    });
  });
}
