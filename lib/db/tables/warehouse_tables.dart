// جدول‌های انبار — Schema نسخه ۳
// طبق docs/ARCHITECTURE_DESIGN.md §۴.۴
// stock_moves = کاردکس و منبع حقیقت موجودی؛ فقط درج، هرگز تغییر/حذف.
// stock_levels فقط کش محاسباتی قابل بازسازی از کاردکس است.
// قاعده علامت qtyBase: مقدار علامت‌دار — ورود/transfer_in/تعدیل مثبت،
// خروج/transfer_out/تعدیل منفی (مجموع علامت‌دار = موجودی).
import 'package:drift/drift.dart';

import 'common.dart';

/// انبار چندگانه (اصلی/شعبه/مرجوعی).
class Warehouses extends Table with IdTimestamps {
  TextColumn get nameFa => text()();
  TextColumn get kind => text().withDefault(const Constant('main'))();
  TextColumn get address => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

/// جایگاه فیزیکی (قفسه/ردیف/سوییچ).
class WarehouseLocations extends Table with IdTimestamps {
  IntColumn get warehouseId => integer().customConstraint(
        'REFERENCES warehouses(id) ON DELETE RESTRICT',
      )();
  TextColumn get code => text()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {warehouseId, code}
      ];
}

/// کاردکس — منبع حقیقت انبار. فقط-append؛ حذف/ویرایش ممنوع.
@TableIndex(
  name: 'idx_stock_moves_kardex',
  columns: {#productId, #warehouseId, #dateG},
)
@TableIndex(name: 'idx_stock_moves_doc', columns: {#docId})
class StockMoves extends Table with IdTimestamps {
  IntColumn get docId => integer().customConstraint(
        'REFERENCES documents(id) ON DELETE RESTRICT',
      )();
  IntColumn get docLineId => integer().nullable().customConstraint(
        'REFERENCES doc_lines(id) ON DELETE RESTRICT',
      )();
  TextColumn get moveKind => text()(); // in/out/transfer_in/transfer_out/adjust
  IntColumn get productId => integer().customConstraint(
        'REFERENCES products(id) ON DELETE RESTRICT',
      )();
  IntColumn get variantId => integer().nullable().customConstraint(
        'REFERENCES variants(id) ON DELETE RESTRICT',
      )();
  IntColumn get unitId => integer().nullable().customConstraint(
        'REFERENCES product_units(id) ON DELETE RESTRICT',
      )();
  RealColumn get qtyBase => real()(); // علامت‌دار، به واحد پایه
  IntColumn get unitCost => integer().withDefault(const Constant(0))(); // ریال
  IntColumn get warehouseId => integer().customConstraint(
        'REFERENCES warehouses(id) ON DELETE RESTRICT',
      )();
  IntColumn get targetWarehouseId => integer().nullable().customConstraint(
        'REFERENCES warehouses(id) ON DELETE RESTRICT',
      )();
  IntColumn get batchId => integer().nullable().customConstraint(
        'REFERENCES batches(id) ON DELETE RESTRICT',
      )();
  TextColumn get serialJson => text().nullable()();
  TextColumn get dateG => text()();
  TextColumn get dateJ => text()();
  IntColumn get moveNo => integer()(); // شماره ترتیبی حرکت از number_sequences
}

/// سطح موجودی (کش قابل بازسازی با rebuildStockLevels از کاردکس).
@TableIndex(
  name: 'idx_stock_levels_key',
  columns: {#productId, #variantId, #warehouseId},
  unique: true,
)
class StockLevels extends Table with IdTimestamps {
  IntColumn get productId => integer()();
  IntColumn get variantId => integer().nullable()();
  IntColumn get warehouseId => integer()();
  RealColumn get qtyBase => real().withDefault(const Constant(0))();
  IntColumn get avgCost => integer().withDefault(const Constant(0))(); // ریال
}

/// لایه‌های بهایی برای روش FIFO (مصرف از قدیمی به جدید).
@TableIndex(name: 'idx_cost_layers_key', columns: {#productId, #warehouseId})
class CostLayers extends Table with IdTimestamps {
  IntColumn get productId => integer().customConstraint(
        'REFERENCES products(id) ON DELETE RESTRICT',
      )();
  IntColumn get variantId => integer().nullable().customConstraint(
        'REFERENCES variants(id) ON DELETE RESTRICT',
      )();
  IntColumn get warehouseId => integer().customConstraint(
        'REFERENCES warehouses(id) ON DELETE RESTRICT',
      )();
  RealColumn get qty => real()(); // علامت‌دار
  IntColumn get unitCost => integer()(); // ریال
  IntColumn get docId => integer().nullable().customConstraint(
        'REFERENCES documents(id) ON DELETE RESTRICT',
      )();
  TextColumn get dateG => text()();
}

/// جلسه انبارگردانی (T23).
class Stocktakes extends Table with IdTimestamps {
  IntColumn get warehouseId => integer().customConstraint(
        'REFERENCES warehouses(id) ON DELETE RESTRICT',
      )();
  TextColumn get dateG => text()();
  TextColumn get dateJ => text()();
  TextColumn get status =>
      text().withDefault(const Constant('draft'))(); // draft/confirmed
  TextColumn get keeper => text().nullable()(); // مسئول شمارش
  TextColumn get note => text().nullable()();
}

/// ردیف شمارش انبارگردانی + مغایرت با سیستم.
@TableIndex(name: 'idx_stocktake_lines_take', columns: {#stocktakeId})
@TableIndex(name: 'idx_stocktake_lines_product', columns: {#productId})
class StocktakeLines extends Table with IdTimestamps {
  IntColumn get stocktakeId => integer().customConstraint(
        'REFERENCES stocktakes(id) ON DELETE RESTRICT',
      )();
  IntColumn get productId => integer().customConstraint(
        'REFERENCES products(id) ON DELETE RESTRICT',
      )();
  IntColumn get variantId => integer().nullable().customConstraint(
        'REFERENCES variants(id) ON DELETE RESTRICT',
      )();
  RealColumn get countedQty => real().withDefault(const Constant(0))();
  RealColumn get systemQty => real().withDefault(const Constant(0))();
  RealColumn get diffQty => real().withDefault(const Constant(0))();
}
