// تست Schema نسخه ۳ — تسک T11
// هدف: اطمینان از اینکه هر ۴۱ جدول واقعاً ساخته می‌شوند، درvariants سطح
// دیتابیس (CHECK دوطرفه، UNIQUE، FK) کار می‌کنند و ترتیب درج FK-سازگار است.
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabinoo/db/app_db.dart';

void main() {
  late AppDb db;

  setUp(() {
    db = AppDb.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('همه ۴۱ جدول Schema v3 ساخته می‌شوند', () async {
    final rows = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table'",
        )
        .get();
    final names = rows
        .map((r) => r.data['name'] as String)
        .where((n) => !n.startsWith('sqlite_') && !n.startsWith('__drift'))
        .toList();
    expect(names.length, 41, reason: 'جدول‌های ساخته‌شده: $names');
    // نمونه جدول‌های کلیدی هر حوزه
    for (final expected in [
      'app_meta',
      'settings',
      'users',
      'roles',
      'user_roles',
      'audit_log',
      'fiscal_years',
      'number_sequences',
      'parties',
      'party_contacts',
      'categories',
      'products',
      'product_units',
      'product_barcodes',
      'product_prices',
      'variants',
      'serials',
      'batches',
      'warehouses',
      'warehouse_locations',
      'stock_moves',
      'stock_levels',
      'cost_layers',
      'stocktakes',
      'stocktake_lines',
      'documents',
      'doc_lines',
      'doc_charges',
      'doc_payments',
      'installments',
      'online_orders',
      'cash_accounts',
      'payments',
      'checks',
      'accounts',
      'account_relations',
      'journal_entries',
      'journal_lines',
      'posting_rules',
      'tax_rates',
      'moadian_invoices',
    ]) {
      expect(names, contains(expected));
    }
  });

  test('درج سازگار با FK در هر ۴۱ جدول موفق است (کابلسیمی اسکیما)', () async {
    // ۱) هسته
    await db.into(db.appMeta).insert(
          AppMetaCompanion.insert(
              key: 'schema_version', value: const Value('3')),
        );
    final user = await db.into(db.users).insert(UsersCompanion.insert(
          username: 'admin',
          displayName: 'مدیر سیستم',
          passwordHash: 'hashed',
        ));
    final role = await db.into(db.roles).insert(RolesCompanion.insert(
          nameFa: 'مدیر',
          permissions: '[{"module":"sales","actions":["view"]}]',
        ));
    await db.into(db.userRoles).insert(
          UserRolesCompanion.insert(userId: user, roleId: role),
        );
    await db.into(db.auditLog).insert(AuditLogCompanion.insert(
          action: 'login',
          entity: 'users',
          entityId: Value(user),
        ));
    await db.into(db.numberSequences).insert(
          NumberSequencesCompanion.insert(scope: 'sales_invoice:1405'),
        );

    // ۲) سال مالی
    final fy = await db.into(db.fiscalYears).insert(FiscalYearsCompanion.insert(
          titleFa: 'سال مالی ۱۴۰۵',
          startG: '2026-03-21',
          endG: '2027-03-20',
          startJ: '1405/01/01',
          endJ: '1405/12/29',
        ));

    // ۳) طرف حساب
    final party = await db.into(db.parties).insert(
          PartiesCompanion.insert(fullName: 'مشتری نمونه'),
        );
    await db.into(db.partyContacts).insert(
          PartyContactsCompanion.insert(
              partyId: party, kind: 'mobile', value: '09120000000'),
        );

    // ۴) کالا
    final category = await db.into(db.categories).insert(
          CategoriesCompanion.insert(nameFa: 'پوشاک'),
        );
    final product = await db.into(db.products).insert(ProductsCompanion.insert(
          nameFa: 'پیراهن مردانه',
          categoryId: Value(category),
        ));
    final unit = await db.into(db.productUnits).insert(
          ProductUnitsCompanion.insert(productId: product, nameFa: 'کارتن'),
        );
    // FK دایره‌ای عمدی: اتصال واحد پایه به کالا
    await (db.update(db.products)..where((u) => u.id.equals(product)))
        .write(ProductsCompanion(baseUnitId: Value(unit)));
    await db.into(db.productBarcodes).insert(
          ProductBarcodesCompanion.insert(
              productId: product, barcode: '1000000000017'),
        );
    await db.into(db.productPrices).insert(
          ProductPricesCompanion.insert(
            productId: product,
            kind: 'sell',
            price: 2500000,
            fromG: '2026-12-19',
            fromJ: '1405/09/28',
          ),
        );
    final variant = await db.into(db.variants).insert(
          VariantsCompanion.insert(productId: product, sku: 'SHIRT-BLACK-L'),
        );
    await db.into(db.serials).insert(
          SerialsCompanion.insert(
              serial: '350000000000001', productId: Value(product)),
        );
    await db.into(db.batches).insert(
          BatchesCompanion.insert(productId: product, batchNo: 'B1405-01'),
        );

    // ۵) انبار
    final wh = await db.into(db.warehouses).insert(
          WarehousesCompanion.insert(nameFa: 'انبار اصلی'),
        );
    await db.into(db.warehouseLocations).insert(
          WarehouseLocationsCompanion.insert(warehouseId: wh, code: 'A-01'),
        );

    // ۶) سند
    final doc = await db.into(db.documents).insert(DocumentsCompanion.insert(
          docType: 'sales_invoice',
          docNo: 1,
          fiscalYearId: fy,
          dateG: '2026-12-19',
          dateJ: '1405/09/28',
          partyId: Value(party),
          warehouseId: Value(wh),
        ));
    final line = await db.into(db.docLines).insert(DocLinesCompanion.insert(
          docId: doc,
          lineNo: 1,
          productNameSnapshot: 'پیراهن مردانه',
          productId: Value(product),
          variantId: Value(variant),
          qtyBase: const Value(2),
        ));
    await db.into(db.docCharges).insert(
          DocChargesCompanion.insert(docId: doc, amount: 50000),
        );

    // ۷) خزانه
    final cash = await db.into(db.cashAccounts).insert(
          CashAccountsCompanion.insert(nameFa: 'صندوق فروشگاه'),
        );
    final payment = await db.into(db.payments).insert(
          PaymentsCompanion.insert(
            kind: 'receipt',
            amount: 1000000,
            dateG: '2026-12-19',
            dateJ: '1405/09/28',
            partyId: Value(party),
            cashAccountId: Value(cash),
          ),
        );
    await db.into(db.docPayments).insert(
          DocPaymentsCompanion.insert(
              docId: doc, paymentId: payment, amount: 1000000),
        );
    await db.into(db.checks).insert(ChecksCompanion.insert(
          direction: 'received',
          amount: 5000000,
          sayadiId: const Value('1234567890123456'),
          dueDateG: const Value('2027-01-20'),
          dueDateJ: const Value('1405/10/30'),
          linkedDocId: Value(doc),
        ));
    await db.into(db.installments).insert(
          InstallmentsCompanion.insert(
            docId: doc,
            seq: 1,
            dueDateG: '2027-01-01',
            dueDateJ: '1405/10/11',
            amount: 2000000,
          ),
        );
    await db.into(db.onlineOrders).insert(
          OnlineOrdersCompanion.insert(
              docId: doc, channel: const Value('digikala')),
        );

    // ۸) حسابداری
    final kol = await db.into(db.accounts).insert(AccountsCompanion.insert(
          code: '1100',
          titleFa: 'دارایی‌های جاری',
          kind: 'kol',
          level: 2,
          nature: const Value('debtor'),
        ));
    final tafsili = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            code: 'TF001',
            titleFa: 'مشتری نمونه',
            kind: 'tafsili',
            level: 4,
            isPostable: const Value(true),
          ),
        );
    await db.into(db.accountRelations).insert(
          AccountRelationsCompanion.insert(accountId: kol, tafsiliId: tafsili),
        );
    final voucher = await db.into(db.journalEntries).insert(
          JournalEntriesCompanion.insert(
            voucherNo: 1,
            fiscalYearId: fy,
            dateG: '2026-12-19',
            dateJ: '1405/09/28',
            kind: 'auto_doc',
            docId: Value(doc),
            createdBy: Value(user),
          ),
        );
    await db.into(db.journalLines).insert(JournalLinesCompanion.insert(
          entryId: voucher,
          lineNo: 1,
          accountId: kol,
          debit: const Value(1000000),
        ));
    await db.into(db.postingRules).insert(
          PostingRulesCompanion.insert(
            event: 'sale_cash',
            debitAccountId: Value(cash),
            creditAccountId: Value(kol),
          ),
        );

    // ۹) مالیات
    await db.into(db.taxRates).insert(
          TaxRatesCompanion.insert(
              nameFa: 'مالیات ارزش افزوده', ratePercent: 10.0),
        );
    await db.into(db.moadianInvoices).insert(
          MoadianInvoicesCompanion.insert(docId: doc),
        );

    // ۱۰) کاردکس + کش موجودی + FIFO + انبارگردانی
    await db.into(db.stockMoves).insert(StockMovesCompanion.insert(
          docId: doc,
          moveKind: 'out',
          productId: product,
          qtyBase: -2,
          warehouseId: wh,
          dateG: '2026-12-19',
          dateJ: '1405/09/28',
          moveNo: 1,
          docLineId: Value(line),
        ));
    await db.into(db.stockLevels).insert(
          StockLevelsCompanion.insert(productId: product, warehouseId: wh),
        );
    await db.into(db.costLayers).insert(
          CostLayersCompanion.insert(
            productId: product,
            warehouseId: wh,
            qty: 10,
            unitCost: 800000,
            dateG: '2026-12-19',
            docId: Value(doc),
          ),
        );
    final take = await db.into(db.stocktakes).insert(StocktakesCompanion.insert(
          warehouseId: wh,
          dateG: '2026-12-19',
          dateJ: '1405/09/28',
          keeper: const Value('انباردار'),
        ));
    await db.into(db.stocktakeLines).insert(
          StocktakeLinesCompanion.insert(
            stocktakeId: take,
            productId: product,
            countedQty: const Value(8),
            systemQty: const Value(10),
          ),
        );

    // هیچ خطایی نبود = همه FK ها و درج‌ها سازگارند
    final docCount = await db.documents.select().get();
    expect(docCount, hasLength(1));
  });

  test('CHECK دوطرفه: ردیف با بدهکار و بستانکار همزمان رد می‌شود', () async {
    final fy = await db.into(db.fiscalYears).insert(FiscalYearsCompanion.insert(
          titleFa: 'سال مالی ۱۴۰۵',
          startG: '2026-03-21',
          endG: '2027-03-20',
          startJ: '1405/01/01',
          endJ: '1405/12/29',
        ));
    final kol = await db.into(db.accounts).insert(AccountsCompanion.insert(
          code: '1100',
          titleFa: 'دارایی‌های جاری',
          kind: 'kol',
          level: 2,
        ));
    final voucher = await db.into(db.journalEntries).insert(
          JournalEntriesCompanion.insert(
            voucherNo: 1,
            fiscalYearId: fy,
            dateG: '2026-12-19',
            dateJ: '1405/09/28',
            kind: 'manual',
          ),
        );
    // ردیف سالم: فقط بدهکار
    await db.into(db.journalLines).insert(JournalLinesCompanion.insert(
          entryId: voucher,
          lineNo: 1,
          accountId: kol,
          debit: const Value(5000),
        ));
    // ردیف نامعتبر: بدهکار و بستانکار همزمان — باید CHECK رد کند
    await expectLater(
      db.into(db.journalLines).insert(JournalLinesCompanion.insert(
            entryId: voucher,
            lineNo: 2,
            accountId: kol,
            debit: const Value(100),
            credit: const Value(50),
          )),
      throwsA(anything),
    );
  });

  test('UNIQUE: شماره سند تکراری در یک سال مالی رد می‌شود', () async {
    final fy = await db.into(db.fiscalYears).insert(FiscalYearsCompanion.insert(
          titleFa: 'سال مالی ۱۴۰۵',
          startG: '2026-03-21',
          endG: '2027-03-20',
          startJ: '1405/01/01',
          endJ: '1405/12/29',
        ));
    final docValues = (
      docType: 'sales_invoice',
      docNo: 7,
      dateG: '2026-12-19',
      dateJ: '1405/09/28'
    );
    await db.into(db.documents).insert(DocumentsCompanion.insert(
          docType: docValues.docType,
          docNo: docValues.docNo,
          fiscalYearId: fy,
          dateG: docValues.dateG,
          dateJ: docValues.dateJ,
        ));
    await expectLater(
      db.into(db.documents).insert(DocumentsCompanion.insert(
            docType: docValues.docType,
            docNo: docValues.docNo, // تکراری
            fiscalYearId: fy,
            dateG: docValues.dateG,
            dateJ: docValues.dateJ,
          )),
      throwsA(anything),
    );
  });

  test('FK: حرکت انبار به سند ناموجود رد می‌شود (foreign_keys = ON)', () async {
    await db.into(db.warehouses).insert(
          WarehousesCompanion.insert(nameFa: 'انبار اصلی'),
        );
    await expectLater(
      db.into(db.stockMoves).insert(StockMovesCompanion.insert(
            docId: 99999, // وجود ندارد
            moveKind: 'in',
            productId: 99999, // وجود ندارد
            qtyBase: 5,
            warehouseId: 1,
            dateG: '2026-12-19',
            dateJ: '1405/09/28',
            moveNo: 1,
          )),
      throwsA(anything),
    );
  });
}
