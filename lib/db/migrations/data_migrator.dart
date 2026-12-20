// مهاجرت داده نسخه ۲ → نسخه ۳ — تسک T13 (فاز M2 نقشه مهاجرت)
//
// نگاشت جدول‌به‌جدول طبق docs/ANALYSIS_REPORT.md §۱۰ و
// docs/ARCHITECTURE_DESIGN.md §۱۰:
//
//   legacy_products (بعد از تغییرنام از products) → products جدید + دسته + واحد
//       + سند تعدیل مهاجرت (اختلاف گردش تاریخی با موجودی ثبت‌شده)
//   customers → parties (customer) + سرفصل تفصیلی + رابط account_relations
//   invoices + invoice_items → documents (sales_invoice, confirmed) + doc_lines
//       + کاردکس فروش (stock_moves) + پرداخت (payments + doc_payments)
//       + سند حسابداری فروش + سند بهای تمام‌شده
//   purchases + purchase_items → documents (purchase_invoice) + تأمین‌کننده
//       خودکار از نام + کاردکس خرید + سند حسابداری خرید
//   sales_returns + items → documents (sales_return, ref=فاکتور) + کاردکس
//       ورود مرجوعی + سند برگشت از فروش
//   expenses → payments (kind=payment) + سند حسابداری هزینه (دسته در یادداشت)
//
// تضمین‌ها:
// * اتمی: همه در یک تراکنش — هر خطا Rollback کامل؛ «داده غلط وارد سیستم
//   جدید نمی‌شود».
// * تبدیل واحد پول تومان→ریال با ضریب [currencyFactor] (پیش‌فرض ۱۰) و ثبت
//   فلگ app_meta.currency_conv_factor برای شفافیت و اصلاح آینده.
// * تراز آزمایشی خودکار در پایان — عدم توازن = استثنا = Rollback.
// * شماره‌های قدیمی فاکتورها در یادداشت سند جدید حفظ می‌شوند؛ شماره‌گذاری
//   جدید از number_sequences ادامه می‌یابد (بعد از مهاجرت بروزرسانی می‌شود).
// * در پایان: stock_levels و cost_layers بازسازی و سند افتتاحیه (موجودی +
//   مطالبات مشتریان + سرمایه) ثبت می‌شود.
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';

import '../app_db.dart';
import '../safety_snapshot.dart';
import '../seeds/default_entities.dart' show kNumberedDocTypes;
import 'migration_utils.dart';
import 'trial_balance.dart';

/// خروجی مهاجرت داده.
class MigrationResult {
  const MigrationResult({
    required this.skipped,
    required this.counts,
    required this.currencyFactor,
    this.trialBalance,
    this.snapshotPath,
  });

  /// true = جدول‌های قدیمی پیدا نشد (چیزی برای مهاجرت نبود).
  final bool skipped;

  /// شمارش موجودیت‌های ساخته‌شده.
  final Map<String, int> counts;

  /// ضریب تبدیل واحد پول اعمال‌شده (۱۰ = تومان→ریال، ۱ = بدون تبدیل).
  final int currencyFactor;

  /// گزارش تراز آزمایشی نهایی (در حالت skip تهی).
  final TrialBalanceReport? trialBalance;

  /// مسیر Snapshot ایمنی گرفته‌شده پیش از مهاجرت (M0).
  final String? snapshotPath;

  @override
  String toString() => 'MigrationResult(skipped: $skipped, factor: '
      '$currencyFactor, counts: $counts, trial: $trialBalance)';
}

/// ردیف کالا در حافظه مهاجرت.
class _MigProduct {
  _MigProduct({
    required this.newId,
    required this.buyR,
    required this.sellR,
    required this.stockFinal,
    this.variantId,
    required this.unitId,
  });

  final int newId;
  final int buyR; // بهای خرید به ریال
  final int sellR;
  final int stockFinal; // موجودی ثبت‌شده در نسخه ۲
  final int? variantId;
  final int unitId;
}

/// طرف حساب ساخته‌شده از داده قدیمی.
class _MigParty {
  const _MigParty(this.partyId, this.tafsiliId, {this.debtToman = 0});

  final int partyId;
  final int tafsiliId;

  /// مانده بدهی مشتری به تومان (فقط برای customers قدیمی).
  final int debtToman;
}

/// یک ردیف سند حسابداری در حافظه.
class _VLine {
  const _VLine(
    this.accountCode,
    this.debit,
    this.credit, {
    this.tafsiliId,
    this.description,
  });

  final String accountCode;
  final int debit;
  final int credit;
  final int? tafsiliId;
  final String? description;
}

/// مراجع پایه مهاجرت — موجودیت‌های Seed و نقشه سرفصل‌ها.
class _Refs {
  _Refs({
    required this.fyId,
    required this.fyYear,
    required this.fyStartG,
    required this.fyStartJ,
    required this.cashAccountId,
    required this.warehouseId,
    required this.adminId,
    required this.accountByCode,
  });

  final int fyId;
  final int fyYear;
  final String fyStartG;
  final String fyStartJ;
  final int cashAccountId;
  final int warehouseId;
  final int adminId;
  final Map<String, _AccountInfo> accountByCode;
}

/// اطلاعات یک سرفصل بر اساس کد.
class _AccountInfo {
  _AccountInfo(this.id, this.kind, this.kolCode);

  final int id;
  final String kind;
  final String? kolCode;
}

/// مهاجرت داده — فقط منطق خالص، بدون UI.
class DataMigrator {
  DataMigrator._();

  /// نام جدول کالای قدیمی پس از تغییرنام (تنها هم‌نامِ v3).
  static const String legacyProductsTable = 'legacy_products';

  /// جدول‌های نسخه ۲ — حضور هرکدام یعنی داده قدیمی وجود دارد.
  static const List<String> legacyTables = [
    'products',
    'customers',
    'invoices',
    'invoice_items',
    'expenses',
    'purchases',
    'purchase_items',
    'sales_returns',
    'sales_return_items',
  ];

  /// شمار جدول‌های قدیمی موجود در دیتابیس باز — جدول تغییرنام‌یافته
  /// (legacy_products) هم جزو داده قدیمی شمرده می‌شود.
  static Future<int> countLegacyTables(AppDb db) async {
    final rows = await db.customSelect(
      "SELECT COUNT(*) AS c FROM sqlite_master WHERE type='table' "
      "AND name IN (${[...legacyTables, legacyProductsTable].map((t) => "'$t'").join(',')})",
    ).get();
    return (rows.first.data['c'] ?? 0) as int;
  }

  /// تغییرنام جدول هم‌نام (products) به legacy_products — پیش از
  /// createAllِ درفت تا جدول v3 تازه ساخته شود. در تراکنش مهاجرت اجرا
  /// می‌شود؛ Rollback نام را نیز برمی‌گرداند.
  static Future<void> renameLegacyCollisions(AppDb db) async {
    final rows = await db.customSelect(
      "SELECT name FROM sqlite_master WHERE type='table' "
      "AND name IN ('products', 'legacy_products')",
    ).get();
    final names = rows.map((r) => r.data['name'] as String).toSet();
    // فقط اگر products با ساختار قدیمی (ستون min_stock) موجود است
    if (names.contains('products')) {
      final cols = await db
          .customSelect('PRAGMA table_info(products)')
          .get()
          .then((r) => r.map((x) => x.data['name'] as String).toSet());
      if (cols.contains('min_stock') && !names.contains('legacy_products')) {
        await db.customStatement('ALTER TABLE products RENAME TO legacy_products');
      }
    }
  }

  /// اجرای مهاجرت — باید داخل تراکنش و پس از SeedRunner صدا زده شود.
  ///
  /// [currencyFactor]: ضریب تبدیل مبالغ (۱۰ = تومان→ریال طبق فرض مأخذ؛
  /// ۱ = داده ریال بوده و بدون تبدیل رد می‌شود).
  static Future<MigrationResult> migrate(
    AppDb db, {
    int currencyFactor = 10,
  }) async {
    final legacyCount = await countLegacyTables(db);
    if (legacyCount == 0) {
      return const MigrationResult(
        skipped: true,
        counts: {},
        currencyFactor: 0,
      );
    }
    if (currencyFactor <= 0) {
      throw MigrationException('ضریب تبدیل واحد پول باید مثبت باشد');
    }

    // ---------- M0: Snapshot ایمنی فایل (خارج از تراکنش) ----------
    String? snapshotPath;
    final dbFile = await _resolveDbFile(db);
    if (dbFile != null && dbFile.existsSync()) {
      final snap = SafetySnapshot().create(
        dbFile: dbFile,
        reason: 'pre_migration_v3',
      );
      snapshotPath = snap.dbFile.path;
    }

    // ---------- M2: تبدیل اتمی ----------
    final counts = <String, int>{};
    int? trialEntries;

    await db.transaction(() async {
      // مراجع seed‌شده (T12 قبل از این فراخوانی اجرا شده است)
      final refs = await _loadRefs(db);

      // ۱) دسته‌ها، کالاها، واحدها، تنوع‌ها
      final products = await _migrateProducts(db, refs, currencyFactor, counts);

      // ۲) مشتریان → طرف حساب + تفصیلی (مانده بدهی در حافظه می‌ماند)
      final parties = await _migrateCustomers(db, refs, currencyFactor, counts);

      // ۳) هزینه‌ها → پرداخت + سند هزینه
      await _migrateExpenses(db, refs, parties, currencyFactor, counts);

      // ۴) خریدها → سند خرید + تأمین‌کننده خودکار + کاردکس + سند حسابداری
      await _migratePurchases(db, refs, parties, products, currencyFactor, counts);

      // ۵) فاکتورهای فروش → سند فروش + کاردکس + پرداخت + سند حسابداری
      final invoiceDocs =
          await _migrateInvoices(db, refs, parties, products, currencyFactor, counts);

      // ۶) برگشت‌های فروش → سند برگشت متصل به فاکتور + کاردکس + سند
      await _migrateSalesReturns(
          db, refs, parties, products, invoiceDocs, currencyFactor, counts);

      // ۷) تعدیل اختلاف موجودی (گردش تاریخی در برابر موجودی ثبت‌شده)
      await _createStockAdjustments(
          db, refs, products, currencyFactor, counts);

      // ۸) سطح موجودی و لایه بهایی (بازسازی از کاردکس + موجودی ثبت‌شده)
      await _rebuildStockLevelsAndLayers(
          db, refs, products, currencyFactor, counts);

      // ۹) سند افتتاحیه: موجودی کالا + مطالبات مشتریان + سرمایه
      await _createOpeningVoucher(db, refs, parties, products,
          currencyFactor, counts);

      // ۱۰) تراز آزمایشی خودکار — عدم توازن = استثنا = Rollback
      final trial = await TrialBalance.checkAll(db);
      trialEntries = trial.entryCount;

      // ۱۱) هم‌ترازسازی همه کران‌های شماره‌گذاری سند با بزرگ‌ترین شماره
      // استفاده‌شده (ایندکس یگانه documents روی fiscal_year_id + doc_no
      // سراسری است؛ کران‌های هر نوع هم به بعد از بیشینه برده می‌شوند تا
      // هیچ استفاده آینده‌ای تداخل نکند)
      final maxRow = await db.customSelect(
        'SELECT COALESCE(MAX(doc_no), 0) AS m FROM documents WHERE fiscal_year_id = ?',
        variables: [Variable.withInt(refs.fyId)],
      ).getSingle();
      final nextDocNoValue = ((maxRow.data['m'] ?? 0) as int) + 1;
      for (final t in kNumberedDocTypes) {
        await (db.update(db.numberSequences)
              ..where((tbl) => tbl.scope.equals('$t:${refs.fyYear}')))
            .write(NumberSequencesCompanion(nextNo: Value(nextDocNoValue)));
      }

      // ۱۲) فلگ‌های اتمام — فقط پس از گذر تراز
      final now = DateTime.now().millisecondsSinceEpoch;
      await _writeMeta(db, 'migrated_v2_to_v3', '1');
      await _writeMeta(db, 'migrated_v2_to_v3_at', '$now');
      await _writeMeta(db, 'currency_conv_done', '1');
      await _writeMeta(db, 'currency_conv_factor', '$currencyFactor');
      await _writeMeta(db, 'migration_pending_confirm', '1');
      counts['app_meta'] = 5;
    });

    counts['journal_entries_verified'] = trialEntries ?? 0;
    return MigrationResult(
      skipped: false,
      counts: counts,
      currencyFactor: currencyFactor,
      snapshotPath: snapshotPath,
    );
  }

  // ===================================================================
  // مراجع پایه
  // ===================================================================

  static Future<_Refs> _loadRefs(AppDb db) async {
    final fy = await (db.select(db.fiscalYears)
          ..where((t) => t.status.equals('open')))
        .get();
    if (fy.isEmpty) {
      throw MigrationException('سال مالی باز یافت نشد — Seed اجرا نشده است؟');
    }
    final f = fy.first;
    final fyYear = int.tryParse(f.startJ.substring(0, 4)) ??
        (throw MigrationException('قالب تاریخ شمسی سال مالی نامعتبر است'));

    final cash = await (db.select(db.cashAccounts)
          ..where((t) => t.nameFa.equals('صندوق فروشگاه')))
        .getSingleOrNull();
    final wh = await (db.select(db.warehouses)
          ..where((t) => t.nameFa.equals('انبار اصلی')))
        .getSingleOrNull();
    final admin = await (db.select(db.users)
          ..where((t) => t.username.equals('admin')))
        .getSingleOrNull();
    if (cash == null || wh == null || admin == null) {
      throw MigrationException(
          'موجودیت‌های پیش‌فرض Seed (صندوق/انبار/مدیر) یافت نشدند');
    }

    final accRows = await db.select(db.accounts).get();
    final byCode = <String, _AccountInfo>{
      for (final a in accRows) a.code: _AccountInfo(a.id, a.kind, a.kolCode),
    };

    return _Refs(
      fyId: f.id,
      fyYear: fyYear,
      fyStartG: f.startG,
      fyStartJ: f.startJ,
      cashAccountId: cash.id,
      warehouseId: wh.id,
      adminId: admin.id,
      accountByCode: byCode,
    );
  }

  // ===================================================================
  // شماره‌گذاری ترتیبی
  // ===================================================================

  static Future<int> _nextNo(AppDb db, String scope) async {
    final row = await (db.select(db.numberSequences)
          ..where((t) => t.scope.equals(scope)))
        .getSingleOrNull();
    if (row == null) {
      await db.into(db.numberSequences).insert(
            NumberSequencesCompanion.insert(scope: scope, nextNo: const Value(2)),
          );
      return 1;
    }
    final n = row.nextNo;
    await (db.update(db.numberSequences)
          ..where((t) => t.scope.equals(scope)))
        .write(NumberSequencesCompanion(nextNo: Value(n + 1)));
    return n;
  }

  static String _docScope(_Refs refs) => 'doc:${refs.fyYear}';

  static String _voucherScope(_Refs refs) => 'voucher:${refs.fyYear}';

  // ===================================================================
  // سند حسابداری
  // ===================================================================

  /// ساخت سند حسابداری قطعی + ردیف‌ها؛ خروجی شناسه سند (or null اگر همه
  /// ردیف‌ها صفر باشند). توازن پیش از درج کنترل می‌شود.
  static Future<int?> _createVoucher(
    AppDb db,
    _Refs refs, {
    required String dateG,
    required String dateJ,
    required String kind,
    required String description,
    required List<_VLine> lines,
    int? docId,
    int? createdAt,
  }) async {
    // حذف ردیف‌های صفر — CHECK دوطرفه اجازه «هر دو صفر» را می‌دهد اما
    // ردیف بی‌معنی را درج نمی‌کنیم
    final active = lines
        .where((l) => l.debit != 0 || l.credit != 0)
        .toList()
      ..sort((a, b) => a.accountCode.compareTo(b.accountCode));
    if (active.isEmpty) return null;

    final totalDebit = active.fold(0, (s, l) => s + l.debit);
    final totalCredit = active.fold(0, (s, l) => s + l.credit);
    if (totalDebit != totalCredit) {
      throw MigrationException(
        'سند «$description» متوازن نیست — بدهکار $totalDebit / بستانکار $totalCredit',
      );
    }

    final voucherNo = await _nextNo(db, _voucherScope(refs));
    final entryId = await db.into(db.journalEntries).insert(
          JournalEntriesCompanion.insert(
            voucherNo: voucherNo,
            fiscalYearId: refs.fyId,
            dateG: dateG,
            dateJ: dateJ,
            kind: kind,
            docId: Value(docId),
            descriptionFa: Value(description),
            status: const Value('final'),
            isBalanced: const Value(true),
            totalDebit: Value(totalDebit),
            totalCredit: Value(totalCredit),
            createdBy: Value(refs.adminId),
            postedAt: Value(createdAt ?? DateTime.now().millisecondsSinceEpoch),
            createdAt: Value(createdAt ?? DateTime.now().millisecondsSinceEpoch),
          ),
        );

    var lineNo = 0;
    for (final l in active) {
      final acc = refs.accountByCode[l.accountCode];
      if (acc == null) {
        throw MigrationException(
          'سرفصل با کد ${l.accountCode} یافت نشد — درخت Seed ناقص است',
        );
      }
      lineNo++;
      await db.into(db.journalLines).insert(
            JournalLinesCompanion.insert(
              entryId: entryId,
              lineNo: lineNo,
              accountId: acc.id,
              kolId: Value(_kolIdOf(refs, acc)),
              moeinId: Value(acc.kind == 'moein' ? acc.id : null),
              tafsiliId: Value(l.tafsiliId),
              tafsiliShanavarId: const Value(null),
              description: Value(l.description),
              debit: Value(l.debit),
              credit: Value(l.credit),
            ),
          );
    }
    return entryId;
  }

  static int? _kolIdOf(_Refs refs, _AccountInfo acc) {
    if (acc.kind == 'kol') return acc.id;
    if (acc.kind == 'moein' && acc.kolCode != null) {
      return refs.accountByCode[acc.kolCode]?.id;
    }
    return null;
  }

  // ===================================================================
  // ۱) کالاها
  // ===================================================================

  static Future<Map<int, _MigProduct>> _migrateProducts(
    AppDb db,
    _Refs refs,
    int f,
    Map<String, int> counts,
  ) async {
    if (!await _tableExists(db, legacyProductsTable)) return {};
    final rows = await _rows(db, 'SELECT * FROM $legacyProductsTable ORDER BY id');
    final result = <int, _MigProduct>{};
    final usedCodes = <String>{};

    // دسته‌ها — از مقادیر متمایز ستون category
    final catNames = rows
        .map((r) => _str(r['category']))
        .where((c) => c.isNotEmpty)
        .toSet();
    final catIds = <String, int>{};
    for (final name in catNames) {
      final existing = await (db.select(db.categories)
            ..where((t) => t.nameFa.equals(name)))
          .getSingleOrNull();
      catIds[name] = existing?.id ??
          await db.into(db.categories).insert(
                CategoriesCompanion.insert(nameFa: name, path: Value(name)),
              );
    }
    counts['categories'] = catIds.length;

    for (final r in rows) {
      final legacyId = _int(r['id']);
      final name = _str(r['name']);
      if (name.isEmpty) {
        throw MigrationException('کالای شماره $legacyId بدون نام است');
      }
      final sku = _str(r['sku']);
      final variant = _str(r['variant']);
      final buyToman = _int(r['buy_price']);
      final sellToman = _int(r['sell_price']);
      final stock = _int(r['stock']);
      final minStock = _int(r['min_stock']);
      final imagePath = _str(r['image_path']);
      final createdAt = _int(r['created_at']);

      var code = sku.isEmpty ? null : sku;
      if (code != null && usedCodes.contains(code)) code = '$code-$legacyId';
      if (code != null) usedCodes.add(code);

      final productId = await db.into(db.products).insert(
            ProductsCompanion.insert(
              code: Value(code),
              // نام پایه؛ تنوع در جدول variants جداگانه نگه داشته می‌شود
              nameFa: name,
              categoryId: Value(catIds[_str(r['category'])]),
              defaultBuyPrice: Value(buyToman * f),
              defaultSellPrice: Value(sellToman * f),
              reorderPoint: Value(minStock.toDouble()),
              imageJson: Value(imagePath.isEmpty ? null : jsonEncode([imagePath])),
              createdAt: Value(createdAt),
              updatedAt: Value(createdAt),
            ),
          );

      final unitId = await db.into(db.productUnits).insert(
            ProductUnitsCompanion.insert(
              productId: productId,
              nameFa: 'عدد',
              factorToBase: const Value(1),
              isDefault: const Value(true),
              createdAt: Value(createdAt),
              updatedAt: Value(createdAt),
            ),
          );
      await (db.update(db.products)..where((t) => t.id.equals(productId)))
          .write(ProductsCompanion(baseUnitId: Value(unitId)));

      int? variantId;
      if (variant.isNotEmpty) {
        variantId = await db.into(db.variants).insert(
              VariantsCompanion.insert(
                productId: productId,
                sku: code ?? 'V-$legacyId',
                attributesJson: Value(jsonEncode({'تنوع': variant})),
                createdAt: Value(createdAt),
                updatedAt: Value(createdAt),
              ),
            );
      }

      result[legacyId] = _MigProduct(
        newId: productId,
        buyR: buyToman * f,
        sellR: sellToman * f,
        stockFinal: stock,
        variantId: variantId,
        unitId: unitId,
      );
    }
    counts['products'] = result.length;
    return result;
  }

  // ===================================================================
  // ۲) مشتریان
  // ===================================================================

  static Future<Map<int, _MigParty>> _migrateCustomers(
    AppDb db,
    _Refs refs,
    int f,
    Map<String, int> counts,
  ) async {
    if (!await _tableExists(db, 'customers')) return {};
    final rows = await _rows(db, 'SELECT * FROM customers ORDER BY id');
    final result = <int, _MigParty>{};
    for (final r in rows) {
      final legacyId = _int(r['id']);
      final party = await _findOrCreateParty(
        db,
        refs,
        kind: 'customer',
        name: _str(r['name']),
        phone: _str(r['phone']),
        note: _str(r['note']),
        code: 'C-$legacyId',
        createdAt: _int(r['created_at']),
        relationKind: 'customer',
        relationAccountCode: '110201',
      );
      result[legacyId] = _MigParty(party.$1, party.$2, debtToman: _int(r['debt']));
    }
    counts['parties_customers'] = result.length;
    return result;
  }

  /// یافتن (بر اساس نام) یا ساختن طرف حساب + سرفصل تفصیلی متناظر.
  static Future<(int, int)> _findOrCreateParty(
    AppDb db,
    _Refs refs, {
    required String kind,
    required String name,
    String phone = '',
    String note = '',
    String? code,
    required int createdAt,
    required String relationKind,
    required String relationAccountCode,
  }) async {
    if (name.isEmpty) {
      throw MigrationException('طرف حساب بدون نام قابل ساخت نیست');
    }
    final existing = await (db.select(db.parties)
          ..where((t) => t.fullName.equals(name) & t.kind.equals(kind)))
        .getSingleOrNull();

    int partyId;
    if (existing != null) {
      partyId = existing.id;
    } else {
      partyId = await db.into(db.parties).insert(
            PartiesCompanion.insert(
              kind: Value(kind),
              code: Value(code),
              fullName: name,
              phone: Value(phone.isEmpty ? null : phone),
              note: Value(note.isEmpty ? null : note),
              createdAt: Value(createdAt),
              updatedAt: Value(createdAt),
            ),
          );
    }

    // سرفصل تفصیلی — یکتا با کد ۹۱xxxxx
    final tafsiliCode =
        '91${kind == 'customer' ? '1' : '2'}${partyId.toString().padLeft(5, '0')}';
    final existingAcc =
        refs.accountByCode[tafsiliCode];
    int tafsiliId;
    if (existingAcc != null) {
      tafsiliId = existingAcc.id;
    } else {
      tafsiliId = await db.into(db.accounts).insert(
            AccountsCompanion.insert(
              code: tafsiliCode,
              titleFa: name,
              kind: 'tafsili',
              level: 5,
              nature: Value(kind == 'customer' ? 'debtor' : 'creditor'),
              isPostable: const Value(true),
              groupCode: const Value('91'),
            ),
          );
      refs.accountByCode[tafsiliCode] = _AccountInfo(tafsiliId, 'tafsili', null);
      final base = refs.accountByCode[relationAccountCode];
      if (base == null) {
        throw MigrationException('سرفصل پایه $relationAccountCode یافت نشد');
      }
      await db.into(db.accountRelations).insert(
            AccountRelationsCompanion.insert(
              accountId: base.id,
              tafsiliId: tafsiliId,
              kind: Value(relationKind),
            ),
          );
    }
    return (partyId, tafsiliId);
  }

  // ===================================================================
  // ۳) هزینه‌ها
  // ===================================================================

  static Future<void> _migrateExpenses(
    AppDb db,
    _Refs refs,
    Map<int, _MigParty> parties,
    int f,
    Map<String, int> counts,
  ) async {
    if (!await _tableExists(db, 'expenses')) return;
    final rows = await _rows(db, 'SELECT * FROM expenses ORDER BY id');
    var paymentCount = 0;
    var voucherCount = 0;
    for (final r in rows) {
      final amount = _int(r['amount']) * f;
      if (amount <= 0) continue;
      final title = _str(r['title']);
      final category = _str(r['category']);
      final note = _str(r['note']);
      final createdAt = _int(r['created_at']);
      final (dateG, dateJ) = MigrationDates.fromEpochMs(createdAt);

      final numberSeq = await _nextNo(db, 'payment_issued:${refs.fyYear}');
      await db.into(db.payments).insert(
            PaymentsCompanion.insert(
              kind: 'payment',
              cashAccountId: Value(refs.cashAccountId),
              method: const Value('cash'),
              amount: amount,
              dateG: dateG,
              dateJ: dateJ,
              note: Value(
                '[مهاجرت v2] هزینه: $title — دسته: ${category.isEmpty ? 'سایر' : category}'
                '${note.isEmpty ? '' : ' — یادداشت: $note'}',
              ),
              numberSeq: Value(numberSeq),
              createdAt: Value(createdAt),
              updatedAt: Value(createdAt),
            ),
          );
      paymentCount++;

      final voucherId = await _createVoucher(
        db,
        refs,
        dateG: dateG,
        dateJ: dateJ,
        kind: 'auto_doc',
        description: 'ارسال خودکار هزینه «$title» (مهاجرت نسخه ۲)',
        lines: [
          _VLine('610206', amount, 0,
              description: 'هزینه $title (دسته ${category.isEmpty ? 'سایر' : category})'),
          _VLine('110101', 0, amount,
              description: 'پرداخت از صندوق بابت هزینه $title'),
        ],
        createdAt: createdAt,
      );
      if (voucherId != null) voucherCount++;
    }
    counts['payments_expenses'] = paymentCount;
    counts['expense_vouchers'] = voucherCount;
  }

  // ===================================================================
  // ۴) خریدها
  // ===================================================================

  static Future<void> _migratePurchases(
    AppDb db,
    _Refs refs,
    Map<int, _MigParty> parties,
    Map<int, _MigProduct> products,
    int f,
    Map<String, int> counts,
  ) async {
    if (!await _tableExists(db, 'purchases')) return;
    final hasItems = await _tableExists(db, 'purchase_items');
    final rows = await _rows(db, 'SELECT * FROM purchases ORDER BY id');
    var docCount = 0;
    var moveCount = 0;
    var voucherCount = 0;
    var supplierCount = 0;
    for (final r in rows) {
      final legacyId = _int(r['id']);
      final total = _int(r['total']) * f;
      final note = _str(r['note']);
      final dateMs = _int(r['date']);
      final createdAt = _int(r['created_at']);
      final (dateG, dateJ) = MigrationDates.fromEpochMs(dateMs);

      // تأمین‌کننده خودکار از نام
      final supplierName = _str(r['supplier_name']);
      (int, int)? supplier;
      if (supplierName.isNotEmpty) {
        final before = refs.accountByCode.values
            .where((a) => a.kind == 'tafsili')
            .length;
        supplier = await _findOrCreateParty(
          db,
          refs,
          kind: 'supplier',
          name: supplierName,
          createdAt: createdAt,
          relationKind: 'supplier',
          relationAccountCode: '210101',
        );
        if (refs.accountByCode.values.where((a) => a.kind == 'tafsili').length >
            before) {
          supplierCount++;
        }
      }

      final docNo = await _nextNo(db, _docScope(refs));
      final docId = await db.into(db.documents).insert(
            DocumentsCompanion.insert(
              docType: 'purchase_invoice',
              docNo: docNo,
              fiscalYearId: refs.fyId,
              status: const Value('confirmed'),
              partyId: Value(supplier?.$1),
              partyNameSnapshot: Value(supplierName.isEmpty ? null : supplierName),
              dateG: dateG,
              dateJ: dateJ,
              subtotal: Value(total),
              total: Value(total),
              creditTotal: Value(total),
              paymentKind: const Value('credit'),
              warehouseId: Value(refs.warehouseId),
              note: Value('[مهاجرت v2] خرید قدیمی #$legacyId'
                  '${note.isEmpty ? '' : ' — یادداشت: $note'}'),
              createdBy: Value(refs.adminId),
              confirmedAt: Value(createdAt),
              createdAt: Value(createdAt),
              updatedAt: Value(createdAt),
            ),
          );
      docCount++;

      final items = hasItems
          ? await _rows(
              db, 'SELECT * FROM purchase_items WHERE purchase_id = ? ORDER BY id',
              [Variable.withInt(legacyId)])
          : const <Map<String, Object?>>[];
      var lineNo = 0;
      for (final it in items) {
        final prod = products[_int(it['product_id'])];
        final qty = _int(it['quantity']).toDouble();
        final unitCost = _int(it['unit_cost']) * f;
        lineNo++;
        final lineId = await db.into(db.docLines).insert(
              DocLinesCompanion.insert(
                docId: docId,
                lineNo: lineNo,
                productId: Value(prod?.newId),
                variantId: Value(prod?.variantId),
                productNameSnapshot:
                    '${_str(it['product_name'])}${_str(it['variant']).isEmpty ? '' : ' (${_str(it['variant'])})'}',
                unitId: Value(prod?.unitId),
                qtyBase: Value(qty),
                qtyUnit: Value(qty),
                unitPrice: Value(unitCost),
                lineTotal: Value(_int(it['quantity']) * unitCost),
                unitCostSource: const Value('legacy'),
                createdAt: Value(createdAt),
                updatedAt: Value(createdAt),
              ),
            );
        if (prod != null && qty > 0) {
          await _insertMove(
            db,
            refs,
            docId: docId,
            docLineId: lineId,
            moveKind: 'in',
            product: prod,
            qtyBase: qty,
            unitCost: unitCost,
            dateG: dateG,
            dateJ: dateJ,
            createdAt: createdAt,
          );
          moveCount++;
        }
      }

      final voucherId = await _createVoucher(
        db,
        refs,
        dateG: dateG,
        dateJ: dateJ,
        kind: 'auto_doc',
        description: 'ارسال خودکار فاکتور خرید (مهاجرت نسخه ۲، خرید #$legacyId)',
        docId: docId,
        lines: [
          _VLine('110401', total, 0, description: 'ورود کالا به انبار'),
          _VLine('210101', 0, total,
              tafsiliId: supplier?.$2,
              description: 'بدهی به تأمین‌کننده $supplierName'),
        ],
        createdAt: createdAt,
      );
      if (voucherId != null) {
        voucherCount++;
        await (db.update(db.documents)..where((t) => t.id.equals(docId)))
            .write(DocumentsCompanion(postedVoucherId: Value(voucherId)));
      }
    }
    counts['purchase_documents'] = docCount;
    counts['stock_moves_purchases'] = moveCount;
    counts['purchase_vouchers'] = voucherCount;
    counts['parties_suppliers'] = supplierCount;
  }

  // ===================================================================
  // ۵) فاکتورهای فروش
  // ===================================================================

  static Future<Map<int, int>> _migrateInvoices(
    AppDb db,
    _Refs refs,
    Map<int, _MigParty> parties,
    Map<int, _MigProduct> products,
    int f,
    Map<String, int> counts,
  ) async {
    if (!await _tableExists(db, 'invoices')) return {};
    final hasItems = await _tableExists(db, 'invoice_items');
    final rows = await _rows(db, 'SELECT * FROM invoices ORDER BY id');
    final invoiceDocs = <int, int>{};
    var moveCount = 0;
    var paymentCount = 0;
    var voucherCount = 0;
    var orphanPartyCount = 0;

    for (final r in rows) {
      final legacyId = _int(r['id']);
      final legacyNumber = _str(r['invoice_number']);
      final subtotal = _int(r['subtotal']) * f;
      final discount = _int(r['discount']) * f;
      final shipping = _int(r['shipping_cost']) * f;
      final total = _int(r['total']) * f;
      final paid = _int(r['paid_amount']) * f;
      final creditPart = total - paid;
      final method = _str(r['payment_method']);
      final shipStatus = _str(r['shipping_status']);
      final tracking = _str(r['tracking_code']);
      final legacyNote = _str(r['note']);
      final createdAt = _int(r['created_at']);
      final (dateG, dateJ) = MigrationDates.fromEpochMs(createdAt);

      // طرف حساب — از customer_id یا از نام
      final customerLegacyId = _intOrNull(r['customer_id']);
      _MigParty? party = customerLegacyId == null ? null : parties[customerLegacyId];
      final customerName = _str(r['customer_name']);
      if (party == null && customerName.isNotEmpty) {
        final before = refs.accountByCode.length;
        final created = await _findOrCreateParty(
          db,
          refs,
          kind: 'customer',
          name: customerName,
          createdAt: createdAt,
          relationKind: 'customer',
          relationAccountCode: '110201',
        );
        party = _MigParty(created.$1, created.$2);
        if (refs.accountByCode.length > before) orphanPartyCount++;
      }

      final docNo = await _nextNo(db, _docScope(refs));
      final docId = await db.into(db.documents).insert(
            DocumentsCompanion.insert(
              docType: 'sales_invoice',
              docNo: docNo,
              fiscalYearId: refs.fyId,
              status: const Value('confirmed'),
              partyId: Value(party?.partyId),
              partyNameSnapshot: Value(customerName.isEmpty ? null : customerName),
              dateG: dateG,
              dateJ: dateJ,
              subtotal: Value(subtotal),
              invoiceDiscount: Value(discount),
              freight: Value(shipping),
              total: Value(total),
              paidTotal: Value(paid),
              cashTotal: Value(paid),
              creditTotal: Value(creditPart),
              paymentKind: Value(
                  paid >= total ? 'cash' : (paid == 0 ? 'credit' : 'mixed')),
              warehouseId: Value(refs.warehouseId),
              shippingStatus:
                  Value(shipStatus.isEmpty || shipStatus == 'none' ? null : shipStatus),
              trackingCode: Value(tracking.isEmpty ? null : tracking),
              note: Value('[مهاجرت v2] شماره قدیمی: $legacyNumber'
                  '${legacyNote.isEmpty ? '' : ' — یادداشت: $legacyNote'}'),
              createdBy: Value(refs.adminId),
              confirmedAt: Value(createdAt),
              createdAt: Value(createdAt),
              updatedAt: Value(createdAt),
            ),
          );
      invoiceDocs[legacyId] = docId;

      // پرداخت ثبت‌شده فاکتور
      if (paid > 0) {
        final payNo = await _nextNo(db, 'payment_receipt:${refs.fyYear}');
        final paymentId = await db.into(db.payments).insert(
              PaymentsCompanion.insert(
                kind: 'receipt',
                partyId: Value(party?.partyId),
                cashAccountId: Value(refs.cashAccountId),
                method: Value(_mapMethod(method)),
                amount: paid,
                dateG: dateG,
                dateJ: dateJ,
                refDocId: Value(docId),
                note: Value('[مهاجرت v2] تسویه فاکتور فروش شماره $legacyNumber'),
                numberSeq: Value(payNo),
                createdAt: Value(createdAt),
                updatedAt: Value(createdAt),
              ),
            );
        await db.into(db.docPayments).insert(
              DocPaymentsCompanion.insert(docId: docId, paymentId: paymentId, amount: paid),
            );
        paymentCount++;
      }

      // ردیف‌ها + کاردکس خروجی + جمع COGS
      final items = hasItems
          ? await _rows(
              db, 'SELECT * FROM invoice_items WHERE invoice_id = ? ORDER BY id',
              [Variable.withInt(legacyId)])
          : const <Map<String, Object?>>[];
      var lineNo = 0;
      var cogs = 0;
      for (final it in items) {
        final prod = products[_int(it['product_id'])];
        final qtyInt = _int(it['quantity']);
        final qty = qtyInt.toDouble();
        final unitSell = _int(it['unit_sell_price']) * f;
        lineNo++;
        final lineId = await db.into(db.docLines).insert(
              DocLinesCompanion.insert(
                docId: docId,
                lineNo: lineNo,
                productId: Value(prod?.newId),
                variantId: Value(prod?.variantId),
                productNameSnapshot:
                    '${_str(it['product_name'])}${_str(it['variant']).isEmpty ? '' : ' (${_str(it['variant'])})'}',
                unitId: Value(prod?.unitId),
                qtyBase: Value(qty),
                qtyUnit: Value(qty),
                unitPrice: Value(unitSell),
                lineTotal: Value(qtyInt * unitSell),
                unitCostSource: const Value('legacy'),
                note: Value('بهای خرید قدیمی: ${_int(it['unit_buy_price'])} تومان'),
                createdAt: Value(createdAt),
                updatedAt: Value(createdAt),
              ),
            );
        if (prod != null && qtyInt > 0) {
          await _insertMove(
            db,
            refs,
            docId: docId,
            docLineId: lineId,
            moveKind: 'out',
            product: prod,
            qtyBase: -qty,
            unitCost: prod.buyR,
            dateG: dateG,
            dateJ: dateJ,
            createdAt: createdAt,
          );
          moveCount++;
          cogs += qtyInt * prod.buyR;
        }
      }

      // سند حسابداری فروش (+بهای تمام‌شده)
      final voucherId = await _createVoucher(
        db,
        refs,
        dateG: dateG,
        dateJ: dateJ,
        kind: 'auto_doc',
        description: 'ارسال خودکار فاکتور فروش شماره $legacyNumber (مهاجرت نسخه ۲)',
        docId: docId,
        lines: [
          if (paid > 0) ...[
            _VLine('110101', paid, 0, description: 'دریافت نقدی فاکتور $legacyNumber'),
            _VLine('410101', 0, paid, description: 'فروش نقدی فاکتور $legacyNumber'),
          ],
          if (creditPart > 0) ...[
            _VLine('110201', creditPart, 0,
                tafsiliId: party?.tafsiliId,
                description: 'مانده دریافتی از ${customerName.isEmpty ? 'مشتری' : customerName}'),
            _VLine('410101', 0, creditPart, description: 'فروش نسیه فاکتور $legacyNumber'),
          ],
          if (cogs > 0) ...[
            _VLine('510101', cogs, 0, description: 'بهای تمام‌شده کالای فروش‌رفته'),
            _VLine('110401', 0, cogs, description: 'خروج کالا از انبار'),
          ],
        ],
        createdAt: createdAt,
      );
      if (voucherId != null) {
        voucherCount++;
        await (db.update(db.documents)..where((t) => t.id.equals(docId)))
            .write(DocumentsCompanion(postedVoucherId: Value(voucherId)));
      }
    }
    counts['sales_documents'] = rows.length;
    counts['stock_moves_sales'] = moveCount;
    counts['doc_payments'] = paymentCount;
    counts['sales_vouchers'] = voucherCount;
    counts['parties_orphan_customers'] = orphanPartyCount;
    return invoiceDocs;
  }

  // ===================================================================
  // ۶) برگشت‌های فروش
  // ===================================================================

  static Future<void> _migrateSalesReturns(
    AppDb db,
    _Refs refs,
    Map<int, _MigParty> parties,
    Map<int, _MigProduct> products,
    Map<int, int> invoiceDocs,
    int f,
    Map<String, int> counts,
  ) async {
    if (!await _tableExists(db, 'sales_returns')) return;
    final hasItems = await _tableExists(db, 'sales_return_items');
    final rows = await _rows(db, 'SELECT * FROM sales_returns ORDER BY id');
    var docCount = 0;
    var moveCount = 0;
    var voucherCount = 0;
    for (final r in rows) {
      final legacyId = _int(r['id']);
      final invoiceLegacyId = _int(r['invoice_id']);
      final legacyNumber = _str(r['invoice_number']);
      final refund = _int(r['refund_total']) * f;
      final customerName = _str(r['customer_name']);
      final reason = _str(r['reason']);
      final dateMs = _int(r['date']);
      final createdAt = _int(r['created_at']);
      final (dateG, dateJ) = MigrationDates.fromEpochMs(dateMs);

      // طرف حساب — از customer_id یا از نام (فاکتور مبدا مرجع است)
      final customerLegacyId = _intOrNull(r['customer_id']);
      _MigParty? party = customerLegacyId == null ? null : parties[customerLegacyId];
      if (party == null && customerName.isNotEmpty) {
        final created = await _findOrCreateParty(
          db,
          refs,
          kind: 'customer',
          name: customerName,
          createdAt: createdAt,
          relationKind: 'customer',
          relationAccountCode: '110201',
        );
        party = _MigParty(created.$1, created.$2);
      }

      final docNo = await _nextNo(db, _docScope(refs));
      final docId = await db.into(db.documents).insert(
            DocumentsCompanion.insert(
              docType: 'sales_return',
              docNo: docNo,
              fiscalYearId: refs.fyId,
              status: const Value('confirmed'),
              partyId: Value(party?.partyId),
              partyNameSnapshot: Value(customerName.isEmpty ? null : customerName),
              dateG: dateG,
              dateJ: dateJ,
              total: Value(refund),
              creditTotal: Value(refund),
              warehouseId: Value(refs.warehouseId),
              refDocId: Value(invoiceDocs[invoiceLegacyId]),
              note: Value('[مهاجرت v2] برگشتی فاکتور شماره $legacyNumber'
                  '${reason.isEmpty ? '' : ' — دلیل: $reason'}'),
              createdBy: Value(refs.adminId),
              confirmedAt: Value(createdAt),
              createdAt: Value(createdAt),
              updatedAt: Value(createdAt),
            ),
          );
      docCount++;

      final items = hasItems
          ? await _rows(
              db, 'SELECT * FROM sales_return_items WHERE return_id = ? ORDER BY id',
              [Variable.withInt(legacyId)])
          : const <Map<String, Object?>>[];
      var lineNo = 0;
      for (final it in items) {
        final prod = products[_int(it['product_id'])];
        final qtyInt = _int(it['quantity']);
        final qty = qtyInt.toDouble();
        final unitSell = _int(it['unit_sell_price']) * f;
        lineNo++;
        final lineId = await db.into(db.docLines).insert(
              DocLinesCompanion.insert(
                docId: docId,
                lineNo: lineNo,
                productId: Value(prod?.newId),
                variantId: Value(prod?.variantId),
                productNameSnapshot:
                    '${_str(it['product_name'])}${_str(it['variant']).isEmpty ? '' : ' (${_str(it['variant'])})'}',
                unitId: Value(prod?.unitId),
                qtyBase: Value(qty),
                qtyUnit: Value(qty),
                unitPrice: Value(unitSell),
                lineTotal: Value(qtyInt * unitSell),
                unitCostSource: const Value('legacy'),
                createdAt: Value(createdAt),
                updatedAt: Value(createdAt),
              ),
            );
        if (prod != null && qtyInt > 0) {
          await _insertMove(
            db,
            refs,
            docId: docId,
            docLineId: lineId,
            moveKind: 'in',
            product: prod,
            qtyBase: qty,
            unitCost: prod.buyR,
            dateG: dateG,
            dateJ: dateJ,
            createdAt: createdAt,
          );
          moveCount++;
        }
      }

      if (refund > 0) {
        final voucherId = await _createVoucher(
          db,
          refs,
          dateG: dateG,
          dateJ: dateJ,
          kind: 'auto_doc',
          description:
              'ارسال خودکار برگشتی فروش (مهاجرت نسخه ۲، فاکتور $legacyNumber)',
          docId: docId,
          lines: [
            _VLine('420101', refund, 0,
                description: 'برگشت از فروش فاکتور $legacyNumber'),
            _VLine('110201', 0, refund,
                tafsiliId: party?.tafsiliId,
                description: 'کاهش مطالبه از ${customerName.isEmpty ? 'مشتری' : customerName}'),
          ],
          createdAt: createdAt,
        );
        if (voucherId != null) {
          voucherCount++;
          await (db.update(db.documents)..where((t) => t.id.equals(docId)))
              .write(DocumentsCompanion(postedVoucherId: Value(voucherId)));
        }
      }
    }
    counts['sales_return_documents'] = docCount;
    counts['stock_moves_returns'] = moveCount;
    counts['sales_return_vouchers'] = voucherCount;
  }

  // ===================================================================
  // ۷) تعدیل اختلاف موجودی
  // ===================================================================

  /// گردش تاریخی کاردکس ممکن است با موجودی ثبت‌شده نسخه ۲ نخواند (کد قدیمی
  /// موجودی را با MAX(0, stock - qty) کم می‌کند و فروشِ بیش از موجودی را
  /// می‌بُرد). اختلاف با سند تعدیل رسمی به سیستم جدید منتقل می‌شود تا
  /// «موجودی جدید == موجودی ثبت‌شده قدیمی» دقیقا برقرار باشد.
  static Future<void> _createStockAdjustments(
    AppDb db,
    _Refs refs,
    Map<int, _MigProduct> products,
    int f,
    Map<String, int> counts,
  ) async {
    // خالص گردش تا این لحظه به‌ازای هر کالا
    final netRows = await db.customSelect(
      'SELECT product_id, SUM(qty_base) AS net FROM stock_moves GROUP BY product_id',
    ).get();
    final net = <int, double>{
      for (final r in netRows)
        (r.data['product_id'] as int): (r.data['net'] as num).toDouble(),
    };

    // موجودی مورد انتظار = موجودی ثبت‌شده نسخه ۲
    final expected = <int, int>{
      for (final e in products.entries) e.value.newId: e.value.stockFinal,
    };

    final diffs = <int, int>{}; // productId → diff (علامت‌دار)
    for (final e in expected.entries) {
      final d = e.value - (net[e.key] ?? 0).round();
      if (d != 0) diffs[e.key] = d;
    }
    if (diffs.isEmpty) return;

    // یک سند برای ورودی‌ها، یک سند برای خروجی‌ها
    final byId = <int, _MigProduct>{
      for (final e in products.entries) e.value.newId: e.value,
    };

    for (final entry in diffs.entries) {
      final docType = entry.value > 0 ? 'adjustment_in' : 'adjustment_out';
      final diff = entry.value;
      final prod = byId[entry.key]!;
      final lineTotal = (diff.abs()) * prod.buyR;

      final docNo = await _nextNo(db, _docScope(refs));
      final (dateG, dateJ) = MigrationDates.fromDateTime(DateTime.now());
      final docId = await db.into(db.documents).insert(
            DocumentsCompanion.insert(
              docType: docType,
              docNo: docNo,
              fiscalYearId: refs.fyId,
              status: const Value('confirmed'),
              dateG: dateG,
              dateJ: dateJ,
              total: Value(lineTotal),
              warehouseId: Value(refs.warehouseId),
              note: const Value(
                  '[مهاجرت v2] تعدیل اختلاف موجودی محاسبه‌شده از گردش تاریخی '
                  'با موجودی ثبت‌شده در نسخه ۲'),
              createdBy: Value(refs.adminId),
              confirmedAt: Value(DateTime.now().millisecondsSinceEpoch),
            ),
          );

      await db.into(db.docLines).insert(
            DocLinesCompanion.insert(
              docId: docId,
              lineNo: 1,
              productId: Value(entry.key),
              variantId: Value(prod.variantId),
              productNameSnapshot: 'تعدیل مهاجرت',
              unitId: Value(prod.unitId),
              qtyBase: Value(diff.toDouble()),
              qtyUnit: Value(diff.toDouble()),
              unitPrice: Value(prod.buyR),
              lineTotal: Value(lineTotal),
              unitCostSource: const Value('migration_adjustment'),
            ),
          );

      await _insertMove(
        db,
        refs,
        docId: docId,
        docLineId: null,
        moveKind: 'adjust',
        product: prod,
        qtyBase: diff.toDouble(),
        unitCost: prod.buyR,
        dateG: dateG,
        dateJ: dateJ,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );
      counts['adjustment_documents'] = (counts['adjustment_documents'] ?? 0) + 1;
    }
  }

  // ===================================================================
  // ۸) سطح موجودی و لایه بهایی
  // ===================================================================

  static Future<void> _rebuildStockLevelsAndLayers(
    AppDb db,
    _Refs refs,
    Map<int, _MigProduct> products,
    int f,
    Map<String, int> counts,
  ) async {
    var levelCount = 0;
    var layerCount = 0;
    for (final p in products.values) {
      // موجودی نهایی = موجودی ثبت‌شده نسخه ۲ (تعدیل‌ها تضمینش کرده‌اند)
      await db.into(db.stockLevels).insert(
            StockLevelsCompanion.insert(
              productId: p.newId,
              variantId: Value(p.variantId),
              warehouseId: refs.warehouseId,
              qtyBase: Value(p.stockFinal.toDouble()),
              avgCost: Value(p.buyR),
            ),
          );
      levelCount++;

      if (p.stockFinal > 0) {
        await db.into(db.costLayers).insert(
              CostLayersCompanion.insert(
                productId: p.newId,
                variantId: Value(p.variantId),
                warehouseId: refs.warehouseId,
                qty: p.stockFinal.toDouble(),
                unitCost: p.buyR,
                dateG: refs.fyStartG,
                createdAt: Value(DateTime.now().millisecondsSinceEpoch),
              ),
            );
        layerCount++;
      }
    }
    counts['stock_levels'] = levelCount;
    counts['cost_layers'] = layerCount;
  }

  // ===================================================================
  // ۹) سند افتتاحیه
  // ===================================================================

  static Future<void> _createOpeningVoucher(
    AppDb db,
    _Refs refs,
    Map<int, _MigParty> parties,
    Map<int, _MigProduct> products,
    int f,
    Map<String, int> counts,
  ) async {
    final lines = <_VLine>[];

    // مطالبات از مشتریان (مانده بدهی نسخه ۲) — یک ردیف به‌ازای هر مشتری
    for (final p in parties.values) {
      if (p.debtToman > 0) {
        final amount = p.debtToman * f;
        lines.add(_VLine(
          '110201',
          amount,
          0,
          tafsiliId: p.tafsiliId,
          description: 'مانده اولیه مشتری (مهاجرت نسخه ۲)',
        ));
      }
    }

    // موجودی کالا به بهای خرید
    final inventoryValue =
        products.values.fold(0, (s, p) => s + p.stockFinal * p.buyR);
    if (inventoryValue > 0) {
      lines.add(_VLine('110401', inventoryValue, 0,
          description: 'موجودی افتتاحیه کالا به بهای خرید (مهاجرت نسخه ۲)'));
    }

    if (lines.isEmpty) return;
    final total = lines.fold(0, (s, l) => s + l.debit);
    lines.add(_VLine('310101', 0, total,
        description: 'سرمایه (آورده مالک) — تراز افتتاحیه مهاجرت'));

    final voucherId = await _createVoucher(
      db,
      refs,
      dateG: refs.fyStartG,
      dateJ: refs.fyStartJ,
      kind: 'auto_opening',
      description: 'سند افتتاحیه حاصل از مهاجرت نسخه ۲ (موجودی + مطالبات)',
      lines: lines,
    );
    if (voucherId != null) counts['opening_voucher'] = 1;
  }

  // ===================================================================
  // کمکی‌ها
  // ===================================================================

  static Future<void> _insertMove(
    AppDb db,
    _Refs refs, {
    required int docId,
    required int? docLineId,
    required String moveKind,
    required _MigProduct product,
    required double qtyBase,
    required int unitCost,
    required String dateG,
    required String dateJ,
    required int createdAt,
  }) async {
    final moveNo = await _nextNo(db, 'stock_move');
    await db.into(db.stockMoves).insert(
          StockMovesCompanion.insert(
            docId: docId,
            docLineId: Value(docLineId),
            moveKind: moveKind,
            productId: product.newId,
            variantId: Value(product.variantId),
            unitId: Value(product.unitId),
            qtyBase: qtyBase,
            unitCost: Value(unitCost),
            warehouseId: refs.warehouseId,
            dateG: dateG,
            dateJ: dateJ,
            moveNo: moveNo,
            createdAt: Value(createdAt),
            updatedAt: Value(createdAt),
          ),
        );
  }

  static String? _mapMethod(String legacy) => switch (legacy) {
        'pos' => 'pos',
        'card' => 'card_transfer',
        'cash' => 'cash',
        _ => null,
      };

  static Future<void> _writeMeta(AppDb db, String key, String value) async {
    await db.into(db.appMeta).insert(
          AppMetaCompanion.insert(key: key, value: Value(value)),
          mode: InsertMode.insertOrReplace,
        );
  }

  static Future<List<Map<String, Object?>>> _rows(
    AppDb db,
    String sql, [
    List<Variable> variables = const [],
  ]) async {
    final rows = await db.customSelect(sql, variables: variables).get();
    return rows.map((r) => r.data).toList();
  }

  /// وجود جدول (اسکیمای قدیمی ممکن است ناقص باشد — داده ممکن است بخشی
  /// از ماژول‌ها استفاده شده باشد).
  static Future<bool> _tableExists(AppDb db, String name) async {
    final rows = await db.customSelect(
      "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [Variable.withString(name)],
    ).get();
    return rows.isNotEmpty;
  }

  /// مسیر فایل دیتابیس باز (برای Snapshot) — حافظه → null.
  static Future<File?> _resolveDbFile(AppDb db) async {
    final rows = await db.customSelect('PRAGMA database_list').get();
    for (final r in rows) {
      if (r.data['name'] == 'main') {
        final file = (r.data['file'] ?? '') as String;
        if (file.isEmpty || file == ':memory:') return null;
        return File(file);
      }
    }
    return null;
  }

  static int _int(Object? v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is num) return v.round();
    return int.tryParse(v.toString()) ?? 0;
  }

  static int? _intOrNull(Object? v) {
    if (v == null) return null;
    if (v is int) return v;
    return int.tryParse(v.toString());
  }

  static String _str(Object? v) => (v ?? '').toString();
}
