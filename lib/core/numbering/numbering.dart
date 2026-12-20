// شماره‌گذاری ترتیبی اسناد — تسک T14 (خالص)
// طبق docs/ARCHITECTURE_DESIGN.md §۴.۱ (جدول number_sequences) و
// §۶ سند طراحی: جایگزین الگوریتم millis نسخه فعلی؛ شماره ترتیبی و یکتا
// به‌ازای هر نوع سند در هر سال مالی.
//
// ساختار scope (هم‌تراز با seedNumberScopes در Seed اولیه T12):
// * «<doc_type>:<سال شمسی>» — اسناد تجاری (فروش/خرید/برگشت/تعدیل/انتقال)
// * «voucher:<سال شمسی>» — اسناد حسابداری
// * «payment_receipt:<سال>» / «payment_issued:<سال>» — خزانه (پیشوند REC/PAY)
// * «stock_move» — کاردکس انبار (سراسری، مستقل از سال)
//
// این فایل خالص است (بدون drift/Flutter) — دسترسی DB در
// lib/repositories/numbering_repository.dart انجام می‌شود.
library;

/// ساخت scope های شماره‌گذاری — قالب واحد، خطای تایپی صفر.
class NumberScopes {
  NumberScopes._();

  /// scope سند تجاری: «sales_invoice:1405».
  static String document(String docTypeCode, int jalaliYear) =>
      '$docTypeCode:$jalaliYear';

  /// scope سند حسابداری: «voucher:1405».
  static String voucher(int jalaliYear) => 'voucher:$jalaliYear';

  /// scope رسید دریافت: «payment_receipt:1405».
  static String paymentReceipt(int jalaliYear) => 'payment_receipt:$jalaliYear';

  /// scope رسید پرداخت: «payment_issued:1405».
  static String paymentIssued(int jalaliYear) => 'payment_issued:$jalaliYear';

  /// scope کاردکس انبار — سراسری و مستقل از سال.
  static const String stockMove = 'stock_move';

  /// مشخصات پیش‌فرض scope (پیشوند/صفر پیش‌برنده) — منطبق با Seed اولیه.
  /// scope ناشناخته → (بدون پیشوند، ۵ رقم).
  static (String?, int) defaultSpec(String scope) {
    if (scope == stockMove) return (null, 7);
    if (scope.startsWith('payment_receipt:')) return ('REC', 5);
    if (scope.startsWith('payment_issued:')) return ('PAY', 5);
    return (null, 5);
  }
}

/// قالب‌بندی شماره نهایی: پیشوند + شماره با صفر پیش‌برنده.
/// examples: (null, 1, 5) → «00001»؛ («REC», 42, 5) → «REC00042».
/// شماره بزرگ‌تر از پدینگ کوتاه نمی‌شود (هرگز رقم حذف نمی‌شود).
class NumberFormatter {
  NumberFormatter._();

  static String format(String? prefix, int number, int padding) {
    if (number < 0) {
      throw ArgumentError.value(number, 'number', 'شماره منفی مجاز نیست');
    }
    if (padding < 0) {
      throw ArgumentError.value(padding, 'padding', 'پدینگ منفی مجاز نیست');
    }
    final digits = number.toString();
    final padded =
        padding > digits.length ? digits.padLeft(padding, '0') : digits;
    if (prefix == null || prefix.isEmpty) return padded;
    return '$prefix$padded';
  }
}

/// نتیجه تخصیص شماره — هم عدد خام (ستون number_seq/doc_no) و هم قالب
/// نهایی (نمایش/چاپ رسید).
class AllocatedNumber {
  const AllocatedNumber({
    required this.scope,
    required this.number,
    required this.prefix,
    required this.padding,
  });

  final String scope;
  final int number;
  final String? prefix;
  final int padding;

  String get formatted => NumberFormatter.format(prefix, number, padding);

  @override
  String toString() =>
      'AllocatedNumber($scope → $formatted [next=${number + 1}])';
}
