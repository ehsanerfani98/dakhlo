// جدول‌های کالا و خدمات — Schema نسخه ۳
// طبق docs/ARCHITECTURE_DESIGN.md §۴.۳
// مهم: موجودی کالا در جدول کالا ذخیره نمی‌شود؛ فقط در stock_levels و منبع
// حقیقت آن stock_moves است. فیلدهای صنعت (پوشاک/لوازم یدکی) اختیاری‌اند.
import 'package:drift/drift.dart';

import 'common.dart';

/// دسته‌بندی درختی — جایگزین رشته آزاد «category» در نسخه فعلی.
@DataClassName('Category')
@TableIndex(name: 'idx_categories_parent', columns: {#parentId})
class Categories extends Table with IdTimestamps {
  IntColumn get parentId => integer().nullable().customConstraint(
        'REFERENCES categories(id) ON DELETE RESTRICT',
      )();
  TextColumn get nameFa => text()();
  // مسیر کامل درخت برای مرتب‌سازی/نمایش (مثل «پوشاک/مردانه/تیشرت»)
  TextColumn get path => text().withDefault(const Constant(''))();
}

/// موجودیت کالا/خدمت.
/// [valuationMethod] wa (میانگین موزون، پیش‌فرض) یا fifo.
/// فیلدهای صنعت: brand (همه)، techCode/carModelsJson (لوازم یدکی)،
/// season/material (پوشاک).
@TableIndex(name: 'idx_products_category', columns: {#categoryId})
@TableIndex(name: 'idx_products_code', columns: {#code})
class Products extends Table with IdTimestamps {
  TextColumn get kind => text().withDefault(const Constant('goods'))();
  TextColumn get code => text().nullable()();
  TextColumn get nameFa => text()();
  IntColumn get categoryId => integer().nullable().customConstraint(
        'REFERENCES categories(id) ON DELETE RESTRICT',
      )();
  // واحد پایه پس از ساخت اولین واحد پر می‌شود (FK دایره‌ای عمدی و مدیریت‌شده)
  IntColumn get baseUnitId => integer().nullable().customConstraint(
        'REFERENCES product_units(id) ON DELETE RESTRICT',
      )();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  BoolColumn get trackSerial => boolean().withDefault(const Constant(false))();
  BoolColumn get trackBatch => boolean().withDefault(const Constant(false))();
  TextColumn get imageJson => text().nullable()();
  RealColumn get reorderPoint => real().withDefault(const Constant(0))();
  RealColumn get reorderQty => real().withDefault(const Constant(0))();
  IntColumn get defaultSellPrice => integer().withDefault(const Constant(0))();
  IntColumn get defaultBuyPrice => integer().withDefault(const Constant(0))();
  TextColumn get valuationMethod => text().withDefault(const Constant('wa'))();
  // فیلدهای اختیاری پروفایل صنعت (T33)
  TextColumn get brand => text().nullable()();
  TextColumn get techCode => text().nullable()();
  TextColumn get carModelsJson => text().nullable()();
  TextColumn get season => text().nullable()();
  TextColumn get material => text().nullable()();
}

/// واحد ثانویه کالا (کارتن = ۱۲ عدد و ...) با ضریب تبدیل به واحد پایه.
@TableIndex(name: 'idx_product_units_product', columns: {#productId})
class ProductUnits extends Table with IdTimestamps {
  IntColumn get productId => integer().customConstraint(
        'REFERENCES products(id) ON DELETE RESTRICT',
      )();
  TextColumn get nameFa => text()();
  RealColumn get factorToBase => real().withDefault(const Constant(1))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  TextColumn get barcode => text().nullable()();
}

/// چند بارکد به‌ازای کالا/واحد — بارکد یکتا در کل سیستم.
@TableIndex(name: 'idx_product_barcodes_product', columns: {#productId})
class ProductBarcodes extends Table with IdTimestamps {
  IntColumn get productId => integer().customConstraint(
        'REFERENCES products(id) ON DELETE RESTRICT',
      )();
  TextColumn get barcode => text().unique()();
  IntColumn get unitId => integer().nullable().customConstraint(
        'REFERENCES product_units(id) ON DELETE RESTRICT',
      )();
}

/// تاریخچه قیمت خرید/فروش با مبنای سند (T25).
@TableIndex(name: 'idx_product_prices_product', columns: {#productId, #kind})
class ProductPrices extends Table with IdTimestamps {
  IntColumn get productId => integer().customConstraint(
        'REFERENCES products(id) ON DELETE RESTRICT',
      )();
  TextColumn get kind => text()(); // buy/sell
  IntColumn get unitId => integer().nullable().customConstraint(
        'REFERENCES product_units(id) ON DELETE RESTRICT',
      )();
  IntColumn get price => integer()(); // ریال
  TextColumn get fromG => text()();
  TextColumn get fromJ => text()();
  IntColumn get sourceDocId => integer().nullable().customConstraint(
        'REFERENCES documents(id) ON DELETE RESTRICT',
      )();
}

/// تنوع کالا (مثلاً مشکی-L) به‌صورت موجودیت مستقل با موجودی خودش.
@DataClassName('Variant')
@TableIndex(name: 'idx_variants_product', columns: {#productId})
class Variants extends Table with IdTimestamps {
  IntColumn get productId => integer().customConstraint(
        'REFERENCES products(id) ON DELETE RESTRICT',
      )();
  TextColumn get sku => text().unique()();
  TextColumn get barcode => text().nullable()();
  // JSON: {"سایز":"L","رنگ":"مشکی"} — پروفایل پوشاک
  TextColumn get attributesJson => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

/// سری‌ساخت/IMEI — فعال‌سازی از تنظیمات (T26).
@DataClassName('Serial')
@TableIndex(name: 'idx_serials_product', columns: {#productId})
@TableIndex(name: 'idx_serials_variant', columns: {#variantId})
class Serials extends Table with IdTimestamps {
  IntColumn get variantId => integer().nullable().customConstraint(
        'REFERENCES variants(id) ON DELETE RESTRICT',
      )();
  IntColumn get productId => integer().nullable().customConstraint(
        'REFERENCES products(id) ON DELETE RESTRICT',
      )();
  TextColumn get serial => text().unique()();
  TextColumn get status => text()
      .withDefault(const Constant('in_stock'))(); // in_stock/sold/returned
  IntColumn get docLineId => integer().nullable().customConstraint(
        'REFERENCES doc_lines(id) ON DELETE RESTRICT',
      )();
}

/// بچ و تاریخ انقضا — فعال‌سازی از تنظیمات (T26).
@DataClassName('Batch')
@TableIndex(name: 'idx_batches_product', columns: {#productId})
class Batches extends Table with IdTimestamps {
  IntColumn get productId => integer().customConstraint(
        'REFERENCES products(id) ON DELETE RESTRICT',
      )();
  TextColumn get batchNo => text()();
  TextColumn get expiryG => text().nullable()();
  TextColumn get expiryJ => text().nullable()();
  RealColumn get qty => real().withDefault(const Constant(0))();

  @override
  List<Set<Column>> get uniqueKeys => [
        {productId, batchNo}
      ];
}
