// تست سرویس تنظیمات گروه‌بندی‌شده — تسک T15
// پوشش: خواندن تایپ‌دار روی داده‌های Seed، fallback، خطای نوع ناهم‌خوان،
// نوشتن هم‌نوع با ثبت updated_by/updated_at، رد نوشتن نامعتبر (کلید
// ناموجود/نوع نادرست)، جریان واکنشی watchAll و سرویس app_meta.
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabinoo/core/result/result.dart';
import 'package:hesabinoo/db/app_db.dart';
import 'package:hesabinoo/services/settings_service.dart';

void main() {
  late AppDb db;
  late SettingsService settings;

  setUp(() {
    db = AppDb.forTesting(NativeDatabase.memory(), seedOnCreate: true);
    settings = SettingsService(db);
  });

  tearDown(() => db.close());

  group('خواندن تایپ‌دار روی Seed', () {
    test('مقادیر پیش‌فرض Seed با نوع درست خوانده می‌شوند', () async {
      expect(
        await settings.getBool('sale', 'default_tax_enabled'),
        isTrue,
      );
      expect(
        await settings.getStr('general', 'currency_display'),
        'toman',
      );
      expect(
        await settings.getInt('checks', 'due_reminder_days'),
        3,
      );
      expect(
        await settings.getStr('store', 'business_type'),
        'general',
      );
      expect(
        await settings.getBool('warehouse', 'allow_negative_stock'),
        isFalse,
      );
    });

    test('کلید ناموجود → مقدار fallback', () async {
      expect(
        await settings.getStr('nope', 'missing', fallback: 'پیش‌فرض'),
        'پیش‌فرض',
      );
      expect(await settings.getInt('nope', 'missing', fallback: 7), 7);
      expect(
        await settings.getBool('nope', 'missing', fallback: true),
        isTrue,
      );
      expect(await settings.get('nope', 'missing'), isNull);
    });

    test('خواندن با نوع ناهم‌خوان → AppException با کد invalid_state',
        () async {
      // sale.default_payment_kind رشته است؛ خواندن بولی باگ فراخوان است.
      await expectLater(
        settings.getBool('sale', 'default_payment_kind'),
        throwsA(isA<AppException>().having(
          (e) => e.error.code,
          'code',
          'invalid_state',
        )),
      );
      await expectLater(
        settings.getInt('store', 'name'),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('کاتالوگ گروه‌ها', () {
    test('۲۷ آیتم در ۱۴ گروه طبق Seed', () async {
      final all = await settings.getAll();
      expect(all.length, 27);
      final groups = await settings.groups();
      expect(groups.length, 14);
      expect(groups.first, 'accounting'); // مرتب الفبایی
    });

    test('getGroup فقط تنظیم‌های همان گروه را می‌دهد', () async {
      final store = await settings.getGroup('store');
      expect(store.length, 5);
      for (final item in store) {
        expect(item.group, 'store');
        expect(item.titleFa, isNotEmpty);
        expect(item.descriptionFa, isNotEmpty);
      }
    });

    test('getAll مرتب بر اساس گروه و کلید است', () async {
      final all = await settings.getAll();
      final keys = all.map((s) => '${s.group}.${s.key}').toList();
      final sorted = [...keys]..sort();
      expect(keys, sorted);
    });
  });

  group('نوشتن', () {
    test('setStr مقدار و updated_by را ذخیره می‌کند', () async {
      final admin = await (db.select(db.users)
            ..where((t) => t.username.equals('admin')))
          .getSingle();
      final res = await settings.setStr(
        'store',
        'name',
        'فروشگاه نمونه',
        updatedBy: admin.id,
      );
      expect(res.isSuccess, isTrue);
      expect(await settings.getStr('store', 'name'), 'فروشگاه نمونه');

      final row = await settings.get('store', 'name');
      expect(row!.updatedBy, admin.id);
      expect(row.updatedAt, isNotNull);
    });

    test('setInt و setBool در ستون هم‌نوع می‌نویسند', () async {
      await settings.setInt('checks', 'due_reminder_days', 7);
      expect(await settings.getInt('checks', 'due_reminder_days'), 7);

      await settings.setBool('warehouse', 'allow_negative_stock', true);
      expect(
        await settings.getBool('warehouse', 'allow_negative_stock'),
        isTrue,
      );
    });

    test('نوشتن با نوع نادرست → failure با پیام فارسی', () async {
      final res = await settings.setStr('checks', 'due_reminder_days', '5');
      expect(res.isFailure, isTrue);
      expect(res.errorOrNull!.code, 'validation');
      expect(res.errorOrNull!.message, contains('int'));
    });

    test('نوشتن روی کلید ناموجود → failure با کد not_found', () async {
      final res = await settings.setStr('newgroup', 'newkey', 'val');
      expect(res.isFailure, isTrue);
      expect(res.errorOrNull!.code, 'not_found');
      expect(res.errorOrNull!.message, contains('newgroup.newkey'));
    });
  });

  group('جریان واکنشی', () {
    test('watchAll پس از نوشتن مقدار جدید صادر می‌کند', () async {
      final emissions = <List<SettingItem>>[];
      final sub = settings.watchAll().listen(emissions.add);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(emissions, isNotEmpty);
      expect(emissions.first.length, 27);

      await settings.setStr('store', 'name', 'فروشگاه الف');
      await Future<void>.delayed(const Duration(milliseconds: 200));

      final last = emissions.last;
      expect(
        last.any((s) =>
            s.group == 'store' &&
            s.key == 'name' &&
            s.strValue == 'فروشگاه الف'),
        isTrue,
      );
      await sub.cancel();
    });
  });

  group('سرویس app_meta', () {
    test('set/get/upsert/remove کلید سیستمی', () async {
      final meta = AppMetaService(db);
      expect(await meta.get('schema_version'), isNull);

      await meta.set('schema_version', value: '3');
      expect(await meta.get('schema_version'), '3');

      await meta.set('schema_version', value: '4');
      expect(await meta.get('schema_version'), '4');

      await meta.set('flag_key');
      expect(await meta.get('flag_key'), isNull);

      await meta.remove('schema_version');
      expect(await meta.get('schema_version'), isNull);
    });
  });
}
