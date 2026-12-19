// اجراکننده Seed اولیه — تسک T12
// طبق docs/ARCHITECTURE_DESIGN.md §۴، §۵.۲ و نقشه مهاجرت M1
// (گزارش تحلیل §۱۰): درخت سرفصل، تنظیمات پیش‌فرض، سال مالی جاری،
// صندوق/بانک و انبار پیش‌فرض، کاربر مدیر + نقش‌های RBAC، نرخ مالیات و
// کران‌های شماره‌گذاری.
//
// قواعد اجرا:
// * همه در یک تراکنش drift — یا کامل یا هیچ (atomic).
// * Idempotent: با فلگ app_meta.seed_v3_done یک‌بار برای همیشه اجرا
//   می‌شود؛ اجرای دوم skip می‌کند (بدون خطا، بدون تکرار).
// * ترتیب درج FK-سازگار: کاربر ← نقش‌ها ← سال مالی ← خزانه/انبار ←
//   تنظیمات ← درخت سرفصل (والد قبل از فرزند) ← قواعد ارسال ← مالیات ←
//   شماره‌گذاری ← فلگ‌ها.
library;

import 'package:drift/drift.dart';

import '../app_db.dart';
import 'chart_of_accounts.dart';
import 'default_entities.dart';
import 'default_settings.dart';

/// خروجی اجرای Seed.
class SeedResult {
  const SeedResult({required this.skipped, required this.counts});

  /// true = به‌خاطر فلگ قبلی اجرا نشد.
  final bool skipped;

  /// شمارش ردیف‌های ایجادشده به‌ازای هر موجودیت.
  final Map<String, int> counts;

  @override
  String toString() =>
      'SeedResult(skipped: $skipped, counts: $counts)';
}

/// قاعده ارسال پیش‌فرض §۵.۲ سند طراحی — (event, debitCode, creditCode,
/// tafsiliSource). کد null یعنی در زمان ارسال، حساب واقعی (مثل صندوقِ
/// پرداخت یا هزینه انتخابی) توسط سرویس ارسال جایگزین می‌شود.
const List<(String, String?, String?, String?)> _seedPostingRules = [
  ('sale_cash', '110101', '410101', null),
  ('sale_credit', '110201', '410101', 'party'),
  ('cogs', '510101', '110401', 'product'),
  ('purchase', '110401', '210101', 'party'),
  ('purchase_return', '210101', '420101', 'party'),
  ('sales_return', '420101', '110201', 'party'),
  ('payment_receipt', '110101', '110201', 'party'),
  ('payment_issued', '210101', '110101', 'party'),
  ('expense', null, '110101', null),
  ('check_bounced', '110201', '110202', 'party'),
];

class SeedRunner {
  SeedRunner._();

  /// کلید فلگ اتمام Seed در app_meta.
  static const String flagKey = 'seed_v3_done';

  /// اجرای Seed — idempotent و اتمی. اگر قبلاً اجرا شده باشد skip می‌کند.
  static Future<SeedResult> run(AppDb db) {
    return db.transaction<SeedResult>(() async {
      final existing = await (db.select(db.appMeta)
            ..where((tbl) => tbl.key.equals(flagKey)))
          .getSingleOrNull();
      if (existing != null) {
        return const SeedResult(skipped: true, counts: {});
      }

      final counts = <String, int>{};

      // ---------- ۱) کاربر مدیر ----------
      final adminId = await db.into(db.users).insert(
        UsersCompanion.insert(
          username: kAdminUsername,
          displayName: 'مدیر سیستم',
          passwordHash: hashPassword(kAdminInitialPassword),
        ),
      );
      counts['users'] = 1;

      // ---------- ۲) نقش‌های RBAC + انتساب مدیر ----------
      var adminRoleId = 0;
      for (final role in defaultRoles()) {
        final roleId = await db.into(db.roles).insert(
          RolesCompanion.insert(
            nameFa: role.nameFa,
            permissions: role.permissionsJson,
          ),
        );
        if (role.nameFa == 'مدیر') adminRoleId = roleId;
      }
      await db.into(db.userRoles).insert(
        UserRolesCompanion.insert(userId: adminId, roleId: adminRoleId),
      );
      counts['roles'] = 4;
      counts['user_roles'] = 1;

      // ---------- ۳) سال مالی جاری ----------
      final fy = FiscalYearRange.current();
      final fyId = await db.into(db.fiscalYears).insert(
        FiscalYearsCompanion.insert(
          titleFa: fy.titleFa,
          startG: fy.startG,
          endG: fy.endG,
          startJ: fy.startJ,
          endJ: fy.endJ,
        ),
      );
      counts['fiscal_years'] = 1;
      assert(fyId > 0);

      // ---------- ۴) صندوق/بانک و انبار پیش‌فرض ----------
      await db.into(db.cashAccounts).insert(
        CashAccountsCompanion.insert(nameFa: 'صندوق فروشگاه'),
      );
      await db.into(db.cashAccounts).insert(
        CashAccountsCompanion.insert(nameFa: 'بانک', kind: const Value('bank')),
      );
      counts['cash_accounts'] = 2;

      await db.into(db.warehouses).insert(
        WarehousesCompanion.insert(nameFa: 'انبار اصلی'),
      );
      counts['warehouses'] = 1;

      // ---------- ۵) تنظیمات پیش‌فرض ----------
      for (final s in seedSettings) {
        await db.into(db.settings).insert(
          SettingsCompanion.insert(
            group: s.group,
            key: s.key,
            valueTyped: s.valueTyped,
            titleFa: s.titleFa,
            descriptionFa: s.descriptionFa,
            valueStr: Value(s.strValue),
            valueInt: Value(s.intValue),
            valueBool: Value(s.boolValue),
          ),
        );
      }
      counts['settings'] = seedSettings.length;

      // ---------- ۶) درخت سرفصل (والد قبل از فرزند) ----------
      final codeToId = <String, int>{};
      Future<void> insertAccount(SeedAccount node, int? parentId) async {
        final id = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            code: node.code,
            titleFa: node.titleFa,
            kind: node.kind,
            level: node.level,
            nature: Value(node.nature),
            isPostable: Value(node.postable),
            parentId: Value(parentId),
            groupCode: Value(_groupCodeOf(node)),
            kolCode: Value(_kolCodeOf(node)),
          ),
        );
        codeToId[node.code] = id;
        for (final child in node.children) {
          await insertAccount(child, id);
        }
      }

      for (final root in seedChartOfAccounts) {
        await insertAccount(root, null);
      }
      counts['accounts'] = codeToId.length;

      // ---------- ۷) قواعد ارسال پیش‌فرض §۵.۲ ----------
      var priority = 0;
      for (final rule in _seedPostingRules) {
        priority++;
        final (event, debitCode, creditCode, tafsiliSource) = rule;
        await db.into(db.postingRules).insert(
          PostingRulesCompanion.insert(
            event: event,
            debitAccountId: Value(
              debitCode == null ? null : codeToId[debitCode],
            ),
            creditAccountId: Value(
              creditCode == null ? null : codeToId[creditCode],
            ),
            tafsiliSource: Value(tafsiliSource),
            priority: Value(priority),
          ),
        );
      }
      counts['posting_rules'] = _seedPostingRules.length;

      // ---------- ۸) نرخ مالیات پیش‌فرض (۱۰٪ — مأخذ §۹) ----------
      await db.into(db.taxRates).insert(
        TaxRatesCompanion.insert(
          nameFa: seedVatRate['name_fa']! as String,
          ratePercent: seedVatRate['rate_percent']! as double,
          kind: Value(seedVatRate['kind']! as String),
          fromDate: Value(seedVatRate['from_date']! as String),
          isDefault: Value(seedVatRate['is_default']! as bool),
          note: Value(seedVatRate['note']! as String),
        ),
      );
      counts['tax_rates'] = 1;

      // ---------- ۹) کران‌های شماره‌گذاری ----------
      final scopes = seedNumberScopes(fy);
      for (final entry in scopes.entries) {
        await db.into(db.numberSequences).insert(
          NumberSequencesCompanion.insert(
            scope: entry.key,
            prefix: Value(entry.value.$1),
            padding: Value(entry.value.$2),
          ),
        );
      }
      counts['number_sequences'] = scopes.length;

      // ---------- ۱۰) فلگ‌های اتمام ----------
      await db.into(db.appMeta).insert(
        AppMetaCompanion.insert(key: flagKey, value: const Value('1')),
      );
      await db.into(db.appMeta).insert(
        AppMetaCompanion.insert(
          key: 'seed_v3_at',
          value: Value(DateTime.now().millisecondsSinceEpoch.toString()),
        ),
      );
      counts['app_meta'] = 2;

      return SeedResult(skipped: false, counts: counts);
    });
  }

  /// کد گروهِ جدِ گره (برای ستون group_code) — برای خودِ گروه، کد خودش.
  static String _groupCodeOf(SeedAccount node) => switch (node.kind) {
        'group' => node.code,
        _ => node.code.substring(0, 2),
      };

  /// کد کلِ جدِ گره (برای ستون kol_code) — برای خودِ کل، کد خودش؛
  /// برای گروه، تعریف‌نشده (null).
  static String? _kolCodeOf(SeedAccount node) => switch (node.kind) {
        'group' => null,
        'kol' => node.code,
        _ => node.code.substring(0, 4),
      };
}
