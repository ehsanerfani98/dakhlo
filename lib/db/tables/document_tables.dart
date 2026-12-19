// جدول‌های اسناد تجاری — Schema نسخه ۳ (ستون فقرات سیستم)
// طبق docs/ARCHITECTURE_DESIGN.md §۴.۵
// چرخه سند: draft → confirmed → returned/canceled؛ حذف فیزیکی فقط draft.
// مبالغ همه INTEGER ریال؛ تاریخ‌ها دوگانه (میلادی برای محاسبه، شمسی برای نمایش).
import 'package:drift/drift.dart';

import 'common.dart';

/// هدر همه اسناد (فروش/خرید/پیش‌فاکتور/سفارش/برگشتی/افتتاحیه/تعدیل/انتقال).
/// doc_no ترتیبی و یکتا به‌ازای هر سال مالی؛ posted_voucher_id پس از ارسال
/// به حسابداری پر می‌شود (هر سند قطعی دقیقاً یک voucher).
@TableIndex(
  name: 'idx_documents_fiscal_no',
  columns: {#fiscalYearId, #docNo},
  unique: true,
)
@TableIndex(name: 'idx_documents_type_status', columns: {#docType, #status})
@TableIndex(name: 'idx_documents_party', columns: {#partyId})
@TableIndex(name: 'idx_documents_date', columns: {#dateG})
@TableIndex(name: 'idx_documents_ref', columns: {#refDocId})
class Documents extends Table with IdTimestamps {
  // sales_invoice/purchase_invoice/pre_invoice_sales/pre_invoice_purchase/
  // order_sales/order_purchase/sales_return/purchase_return/
  // opening_stock/adjustment_in/adjustment_out/transfer
  TextColumn get docType => text()();
  IntColumn get docNo => integer()();
  IntColumn get fiscalYearId => integer().customConstraint(
        'REFERENCES fiscal_years(id) ON DELETE RESTRICT',
      )();
  TextColumn get status => text().withDefault(
      const Constant('draft'))(); // draft/confirmed/returned/canceled
  IntColumn get partyId => integer().nullable().customConstraint(
        'REFERENCES parties(id) ON DELETE RESTRICT',
      )();
  TextColumn get partyNameSnapshot => text().nullable()();
  TextColumn get dateG => text()();
  TextColumn get dateJ => text()();
  IntColumn get subtotal => integer().withDefault(const Constant(0))();
  IntColumn get lineDiscount => integer().withDefault(const Constant(0))();
  IntColumn get invoiceDiscount => integer().withDefault(const Constant(0))();
  IntColumn get freight => integer().withDefault(const Constant(0))();
  IntColumn get otherCost => integer().withDefault(const Constant(0))();
  IntColumn get taxAmount => integer().withDefault(const Constant(0))();
  RealColumn get taxRateUsed => real().nullable()();
  IntColumn get total => integer().withDefault(const Constant(0))();
  IntColumn get paidTotal => integer().withDefault(const Constant(0))();
  IntColumn get cashTotal => integer().withDefault(const Constant(0))();
  IntColumn get creditTotal => integer().withDefault(const Constant(0))();
  TextColumn get paymentKind =>
      text().nullable()(); // cash/credit/installment/mixed
  IntColumn get warehouseId => integer().nullable().customConstraint(
        'REFERENCES warehouses(id) ON DELETE RESTRICT',
      )();
  IntColumn get targetWarehouseId => integer().nullable().customConstraint(
        'REFERENCES warehouses(id) ON DELETE RESTRICT',
      )();
  // زنجیره اسناد: پیش‌فاکتور → سفارش → فاکتور → برگشت
  IntColumn get refDocId => integer().nullable().customConstraint(
        'REFERENCES documents(id) ON DELETE RESTRICT',
      )();
  TextColumn get shippingStatus => text().nullable()(); // آنلاین‌شاپ/مرسولات
  TextColumn get trackingCode => text().nullable()();
  TextColumn get note => text().nullable()();
  IntColumn get postedVoucherId => integer().nullable().customConstraint(
        'REFERENCES journal_entries(id) ON DELETE RESTRICT',
      )();
  IntColumn get createdBy => integer().nullable().customConstraint(
        'REFERENCES users(id) ON DELETE RESTRICT',
      )();
  IntColumn get confirmedAt => integer().nullable()(); // epoch ms
}

/// ردیف‌های همه اسناد.
@TableIndex(name: 'idx_doc_lines_doc', columns: {#docId})
@TableIndex(name: 'idx_doc_lines_product', columns: {#productId})
class DocLines extends Table with IdTimestamps {
  IntColumn get docId => integer().customConstraint(
        'REFERENCES documents(id) ON DELETE RESTRICT',
      )();
  IntColumn get lineNo => integer()();
  // nullable برای ردیف خدمت/دستی
  IntColumn get productId => integer().nullable().customConstraint(
        'REFERENCES products(id) ON DELETE RESTRICT',
      )();
  IntColumn get variantId => integer().nullable().customConstraint(
        'REFERENCES variants(id) ON DELETE RESTRICT',
      )();
  TextColumn get productNameSnapshot => text()();
  IntColumn get unitId => integer().nullable().customConstraint(
        'REFERENCES product_units(id) ON DELETE RESTRICT',
      )();
  RealColumn get unitFactor => real().withDefault(const Constant(1))();
  RealColumn get qtyBase => real().withDefault(const Constant(0))();
  RealColumn get qtyUnit => real().withDefault(const Constant(0))();
  IntColumn get unitPrice => integer().withDefault(const Constant(0))(); // ریال
  IntColumn get lineDiscount => integer().withDefault(const Constant(0))();
  RealColumn get taxRate => real().nullable()();
  IntColumn get taxAmount => integer().withDefault(const Constant(0))();
  IntColumn get lineTotal => integer().withDefault(const Constant(0))();
  TextColumn get unitCostSource => text().nullable()(); // منبع بهای تمام‌شده
  TextColumn get note => text().nullable()();
}

/// هزینه‌های جانبی سند و نحوه تخصیص به بهای تمام‌شده.
class DocCharges extends Table with IdTimestamps {
  IntColumn get docId => integer().customConstraint(
        'REFERENCES documents(id) ON DELETE RESTRICT',
      )();
  TextColumn get kind =>
      text().withDefault(const Constant('other'))(); // freight/other
  TextColumn get title => text().nullable()();
  IntColumn get amount => integer()(); // ریال
  TextColumn get allocationRule =>
      text().withDefault(const Constant('by_value'))(); // by_value/by_qty/none
}

/// تخصیص پرداخت‌ها به سند — چند پرداخت روی یک سند و بالعکس (تسویه چندفاکتوری).
@TableIndex(name: 'idx_doc_payments_payment', columns: {#paymentId})
class DocPayments extends Table with IdTimestamps {
  IntColumn get docId => integer().customConstraint(
        'REFERENCES documents(id) ON DELETE RESTRICT',
      )();
  IntColumn get paymentId => integer().customConstraint(
        'REFERENCES payments(id) ON DELETE RESTRICT',
      )();
  IntColumn get amount => integer()(); // ریال

  @override
  List<Set<Column>> get uniqueKeys => [
        {docId, paymentId}
      ];
}

/// اقساط فروش (T30).
@TableIndex(name: 'idx_installments_doc', columns: {#docId})
class Installments extends Table with IdTimestamps {
  IntColumn get docId => integer().customConstraint(
        'REFERENCES documents(id) ON DELETE RESTRICT',
      )();
  IntColumn get seq => integer()();
  TextColumn get dueDateG => text()();
  TextColumn get dueDateJ => text()();
  IntColumn get amount => integer()(); // ریال
  TextColumn get status => text().withDefault(const Constant('pending'))();
  IntColumn get paidPaymentId => integer().nullable().customConstraint(
        'REFERENCES payments(id) ON DELETE RESTRICT',
      )();

  @override
  List<Set<Column>> get uniqueKeys => [
        {docId, seq}
      ];
}

/// پروفایل آنلاین‌شاپ روی سند فروش (T33) — فقط ثبت وضعیت و رهگیری.
@DataClassName('OnlineOrder')
class OnlineOrders extends Table with IdTimestamps {
  IntColumn get docId => integer().customConstraint(
        'REFERENCES documents(id) ON DELETE RESTRICT',
      )();
  TextColumn get channel =>
      text().nullable()(); // digikala/basalam/instagram/...
  // pending/processing/packed/shipped/delivered/returned
  TextColumn get status => text().withDefault(const Constant('pending'))();
  TextColumn get trackingCode => text().nullable()();
  TextColumn get courier => text().nullable()();
}
