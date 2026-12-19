import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'tables/accounting_tables.dart';
import 'tables/core_tables.dart';
import 'tables/document_tables.dart';
import 'tables/party_tables.dart';
import 'tables/product_tables.dart';
import 'tables/tax_tables.dart';
import 'tables/treasury_tables.dart';
import 'tables/warehouse_tables.dart';
import 'seeds/seed_runner.dart';

part 'app_db.g.dart';

/// دیتابیس اصلی «حسابینو» نسخه ۳ — موتور Drift روی SQLite
///
/// تسک T11: تعریف کامل Schema نسخه ۳ (۴۱ جدول، ۸ حوزه) طبق
/// docs/ARCHITECTURE_DESIGN.md §۴ — هسته/طرف حساب/کالا/انبار/اسناد/
/// خزانه/حسابداری/مالیات.
///
/// مسیر فایل عمداً همان فایل فعلی برنامه (`dakhlo_v1.db`) است تا مهاجرت
/// درجا (v2→v3) طبق فاز M0–M2 نقشه مهاجرت، بدون ساخت فایل دوم انجام شود.
/// تا پیش از سوئیچ ماژول‌ها (فاز M3)، هیچ ویجتی مستقیماً از این کلاس
/// استفاده نمی‌کند و کد فعلی sqflite به کار خودش ادامه می‌دهد.
@DriftDatabase(tables: [
  // هسته و زیرساخت — §۴.۱
  AppMeta,
  Settings,
  Users,
  Roles,
  UserRoles,
  AuditLog,
  FiscalYears,
  NumberSequences,
  // طرف حساب‌ها — §۴.۲
  Parties,
  PartyContacts,
  // کالا و خدمات — §۴.۳
  Categories,
  Products,
  ProductUnits,
  ProductBarcodes,
  ProductPrices,
  Variants,
  Serials,
  Batches,
  // انبار — §۴.۴
  Warehouses,
  WarehouseLocations,
  StockMoves,
  StockLevels,
  CostLayers,
  Stocktakes,
  StocktakeLines,
  // اسناد تجاری — §۴.۵
  Documents,
  DocLines,
  DocCharges,
  DocPayments,
  Installments,
  OnlineOrders,
  // خزانه‌داری — §۴.۶
  CashAccounts,
  Payments,
  Checks,
  // حسابداری — §۴.۷
  Accounts,
  AccountRelations,
  JournalEntries,
  JournalLines,
  PostingRules,
  // مالیات و مؤدیان — §۴.۸
  TaxRates,
  MoadianInvoices,
])
class AppDb extends _$AppDb {
  /// سازنده اصلی — روی فایل فعلی برنامه باز می‌شود؛ در نصب تازه (onCreate)
  /// Seed اولیه اجرا می‌شود و روی مهاجرت v2→v3 اثری نمی‌گذارد
  /// (فراخوانی Seed پس از مهاجرت داده، در T13 انجام می‌شود).
  AppDb({bool seedOnCreate = true})
      : _seedOnCreate = seedOnCreate,
        super(_openConnection());

  /// نسخه تست با Executor دلخواه (حافظه) — بدون sqflite و بدون فایل فیزیکی؛
  /// Seed به‌صورت پیش‌فرض غیرفعال است تا تست‌های ساختاری مستقل بمانند؛
  /// تست‌های Seed با seedOnCreate: true یا فراخوانی مستقیم SeedRunner.run.
  AppDb.forTesting(super.executor, {bool seedOnCreate = false})
      : _seedOnCreate = seedOnCreate;

  final bool _seedOnCreate;
  // نسخه Schema جدید (v3). مهاجرت از user_version فعلی (2) در T13
  // با MigrationStrategy سفارشی و Snapshot ایمنی (M0) پیاده می‌شود.
  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        beforeOpen: (details) async {
          // اجبار کلیدهای خارجی در هر بازشدن — طبق قاعده §۴ سند طراحی
          // (همه FK ها با ON DELETE RESTRICT ساخته شده‌اند؛ بدون این PRAGMA
          // SQLite به‌صورت پیش‌فرض FK ها را نادیده می‌گیرد).
          await customStatement('PRAGMA foreign_keys = ON');

          // Seed اولیه فقط برای نصب تازه (اسکیمای صفر تا سه). مهاجرت
          // v2→v3 خودش پس از تبدیل داده (T13) Seed را فرامی‌خواند.
          if (_seedOnCreate && details.versionBefore == null) {
            await SeedRunner.run(this);
          }
        },
      );
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    // همان مسیر دیتابیس فعلی (getDatabasesPath پکیج sqflite) برای هم‌زیستی
    // و مهاجرت درجا.
    final dir = Directory(await getDatabasesPath());
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File(p.join(dir.path, 'dakhlo_v1.db'));
    return NativeDatabase.createInBackground(file);
  });
}
