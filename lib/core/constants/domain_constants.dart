// ثابت‌های دامنه — تسک T14
// طبق docs/ARCHITECTURE_DESIGN.md §۳ (core/constants) و ستون‌های Schema v3.
//
// قواعد:
// * مقدار ماشین (code) دقیقاً همان رشته‌ای است که در DB ذخیره می‌شود —
//   با کامنت‌های ستون‌های lib/db/tables و داده Seed هم‌تراز است.
// * [fa] برچسب فارسی نمایشی؛ هرگز در DB ذخیره نمی‌شود.
// * DB رشته می‌گیرد؛ سرویس‌ها با [enumFromCode] تبدیل می‌کنند و هر مقدار
//   ناشناخته در مرز ورودی رد می‌شود (نه در خروجی).
// * این فایل خالص است — بدون Flutter.
library;

/// قرارداد مشترک enum های کدگذاری‌شده.
mixin CodedEnum {
  /// مقدار ذخیره‌سازی در DB (لاتین، snake_case).
  String get code;

  /// برچسب فارسی نمایشی.
  String get fa;
}

/// یافتن enum از کد ذخیره‌شده — ناشناخته → null (مرز ورودی باید رد کند).
R? enumFromCode<R extends Enum>(List<R> values, String code) {
  for (final v in values) {
    if ((v as CodedEnum).code == code) return v;
  }
  return null;
}

/// برچسب فارسی کد ذخیره‌شده — ناشناخته → null (UI تصمیم می‌گیرد).
String? enumFaOf<R extends Enum>(List<R> values, String code) {
  for (final v in values) {
    final coded = v as CodedEnum;
    if (coded.code == code) return coded.fa;
  }
  return null;
}

// ---------------------------------------------------------------------------
// اسناد تجاری — §۴.۵ (documents.doc_type) و Seed کران‌های شماره‌گذاری
// ---------------------------------------------------------------------------

/// نوع سند تجاری — ۱۲ نوع شماره‌دار (مطابق kNumberedDocTypes در Seed).
enum DocType with CodedEnum {
  salesInvoice('sales_invoice', 'فاکتور فروش'),
  purchaseInvoice('purchase_invoice', 'فاکتور خرید'),
  preInvoiceSales('pre_invoice_sales', 'پیش‌فاکتور فروش'),
  preInvoicePurchase('pre_invoice_purchase', 'پیش‌فاکتور خرید'),
  orderSales('order_sales', 'سفارش فروش'),
  orderPurchase('order_purchase', 'سفارش خرید'),
  salesReturn('sales_return', 'برگشت از فروش'),
  purchaseReturn('purchase_return', 'برگشت از خرید'),
  openingStock('opening_stock', 'افتتاحیه انبار'),
  adjustmentIn('adjustment_in', 'تعدیل افزایشی موجودی'),
  adjustmentOut('adjustment_out', 'تعدیل کاهشی موجودی'),
  transfer('transfer', 'انتقال بین انبار');

  const DocType(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// وضعیت سند — چرخه §۷ سند طراحی: draft→confirmed→returned/canceled.
enum DocStatus with CodedEnum {
  draft('draft', 'پیش‌نویس'),
  confirmed('confirmed', 'قطعی'),
  returned('returned', 'برگشت‌خورده'),
  canceled('canceled', 'لغو‌شده');

  const DocStatus(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// نوع پرداخت سند (documents.payment_kind).
enum DocPaymentKind with CodedEnum {
  cash('cash', 'نقدی'),
  credit('credit', 'نسیه'),
  installment('installment', 'اقساطی'),
  mixed('mixed', 'ترکیبی');

  const DocPaymentKind(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// نوع هزینه جانبی سند (doc_charges.kind).
enum ChargeKind with CodedEnum {
  freight('freight', 'حمل و نقل'),
  other('other', 'سایر');

  const ChargeKind(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// قاعده تخصیص هزینه جانبی به بهای تمام‌شده (doc_charges.allocation_rule).
enum ChargeAllocation with CodedEnum {
  byValue('by_value', 'به نسبت ارزش ردیف'),
  byQty('by_qty', 'به نسبت تعداد ردیف'),
  none('none', 'بدون تخصیص');

  const ChargeAllocation(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// وضعیت قسط (installments.status).
enum InstallmentStatus with CodedEnum {
  pending('pending', 'سررسید نشده'),
  paid('paid', 'پرداخت‌شده'),
  canceled('canceled', 'ابطال‌شده');

  const InstallmentStatus(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// وضعیت سفارش آنلاین‌شاپ (online_orders.status).
enum OnlineOrderStatus with CodedEnum {
  pending('pending', 'در انتظار پردازش'),
  processing('processing', 'در حال پردازش'),
  packed('packed', 'بسته‌بندی‌شده'),
  shipped('shipped', 'ارسال‌شده'),
  delivered('delivered', 'تحویل‌شده'),
  returned('returned', 'مرجوع‌شده');

  const OnlineOrderStatus(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

// ---------------------------------------------------------------------------
// خزانه و چک — §۴.۶
// ---------------------------------------------------------------------------

/// نوع رسید خزانه (payments.kind).
enum PaymentDirection with CodedEnum {
  receipt('receipt', 'دریافت'),
  payment('payment', 'پرداخت'),
  transfer('transfer', 'انتقال بین حساب‌ها');

  const PaymentDirection(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// روش پرداخت/دریافت (payments.method).
enum PaymentMethod with CodedEnum {
  cash('cash', 'نقد'),
  cardTransfer('card_transfer', 'کارت به کارت'),
  pos('pos', 'کارتخوان'),
  check('check', 'چک'),
  other('other', 'سایر');

  const PaymentMethod(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// نوع کارت خزانه (cash_accounts.kind).
enum CashAccountKind with CodedEnum {
  cash('cash', 'صندوق'),
  bank('bank', 'بانک'),
  pos('pos', 'کارتخوان');

  const CashAccountKind(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// جهت چک (checks.direction).
enum CheckDirection with CodedEnum {
  received('received', 'دریافتی'),
  issued('issued', 'پرداختی');

  const CheckDirection(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// وضعیت چک (checks.status) — گردش کامل مطابق سامانه صیادی.
enum CheckStatus with CodedEnum {
  inHand('in_hand', 'نزد صندوق'),
  deposited('deposited', 'در جریان وصول (واريز به بانک)'),
  endorsed('endorsed', 'خرج‌شده (ظهر‌شده)'),
  transferred('transferred', 'انتقال‌شده'),
  cashed('cashed', 'وصول‌شده'),
  bounced('bounced', 'برگشتی'),
  canceled('canceled', 'ابطال‌شده'),
  returnedToIssuer('returned_to_issuer', 'بازگشت به صادرکننده');

  const CheckStatus(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

// ---------------------------------------------------------------------------
// طرف حساب‌ها — §۴.۲
// ---------------------------------------------------------------------------

/// نوع طرف حساب (parties.kind).
enum PartyKind with CodedEnum {
  customer('customer', 'مشتری'),
  supplier('supplier', 'تأمین‌کننده'),
  both('both', 'مشتری و تأمین‌کننده');

  const PartyKind(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// نوع راه تماس (party_contacts.kind).
enum ContactKind with CodedEnum {
  phone('phone', 'تلفن'),
  mobile('mobile', 'موبایل'),
  email('email', 'ایمیل'),
  telegram('telegram', 'تلگرام'),
  other('other', 'سایر');

  const ContactKind(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

// ---------------------------------------------------------------------------
// کالا — §۴.۳
// ---------------------------------------------------------------------------

/// نوع آیتم کالا/خدمت (products.kind).
enum ProductKind with CodedEnum {
  goods('goods', 'کالا'),
  service('service', 'خدمت');

  const ProductKind(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// روش ارزش‌گذاری موجودی (products.valuation_method).
enum ValuationMethod with CodedEnum {
  wa('wa', 'میانگین موزون'),
  fifo('fifo', 'فایفو (FIFO)');

  const ValuationMethod(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// نوع قیمت ثبت‌شده (product_prices.kind).
enum PriceKind with CodedEnum {
  buy('buy', 'خرید'),
  sell('sell', 'فروش');

  const PriceKind(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

// ---------------------------------------------------------------------------
// حسابداری — §۴.۷
// ---------------------------------------------------------------------------

/// نوع سرفصل (accounts.kind) — تفصیلی‌ها از طریق account_relations.
enum AccountKind with CodedEnum {
  group('group', 'گروه'),
  kol('kol', 'کل'),
  moein('moein', 'معین'),
  tafsili('tafsili', 'تفصیلی');

  const AccountKind(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// ماهیت حساب (accounts.nature).
enum AccountNature with CodedEnum {
  debtor('debtor', 'بدهکار'),
  creditor('creditor', 'بستانکار');

  const AccountNature(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// نوع سند حسابداری (journal_entries.kind).
enum JournalKind with CodedEnum {
  manual('manual', 'دستی'),
  autoOpening('auto_opening', 'افتتاحیه (خودکار)'),
  autoDoc('auto_doc', 'اسناد تجاری (خودکار)'),
  autoAdjust('auto_adjust', 'تعدیل (خودکار)'),
  autoClosing('auto_closing', 'اختتامیه (خودکار)');

  const JournalKind(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

/// وضعیت سند حسابداری (journal_entries.status).
enum JournalStatus with CodedEnum {
  draft('draft', 'پیش‌نویس'),
  temporary('temporary', 'موقت'),
  finalStatus('final', 'قطعی');

  const JournalStatus(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}

// ---------------------------------------------------------------------------
// هسته — §۴.۱
// ---------------------------------------------------------------------------

/// وضعیت سال مالی (fiscal_years.status) — فقط یک سال باز هم‌زمان.
enum FiscalStatus with CodedEnum {
  open('open', 'باز'),
  closed('closed', 'بسته');

  const FiscalStatus(this.code, this.fa);

  @override
  final String code;

  @override
  final String fa;
}
