// موجودیت‌های پایه پیش‌فرض — Seed اولیه (تسک T12)
// طبق docs/ARCHITECTURE_DESIGN.md §۴.۱/§۴.۶/§۴.۸ و نقشه M1 در گزارش تحلیل:
// «سال مالی جاری، صندوق و یک انبار پیش‌فرض» + کاربر مدیر و نقش‌های RBAC.
//
// نکته‌ها:
// * سال مالی از تاریخ امروز دستگاه محاسبه می‌شود (نه هاردکد ۱۴۰۵).
// * کارت‌های خزانه با مانده اولیه صفر ساخته می‌شوند؛ مانده واقعی افتتاحیه
//   فقط با سند حسابداری افتتاحیه (T13/T28) وارد می‌شود تا دوباره‌شماری نشود.
// * رمز اولیه مدیر: «admin123» — با hash نمک‌دار و فرمت خودتوضیح ذخیره
//   می‌شود و تنظیم security.admin_must_change_password=true ورود اول را به
//   تغییر رمز وادار می‌کند؛ سرویس احراز هویت (T15) فرمت hash را نهایی می‌کند.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:shamsi_date/shamsi_date.dart';

/// رمز اولیه کاربر مدیر — در اولین ورود باید عوض شود (تنظیم امنیتی مربوطه
/// در seedSettings موجود است).
const String kAdminUsername = 'admin';
const String kAdminInitialPassword = 'admin123';

/// سال مالی جاری بر اساس امروز دستگاه.
class FiscalYearRange {
  FiscalYearRange._(this.jalaliYear, this.startJ, this.endJ, this.startG,
      this.endG);

  final int jalaliYear;
  final String startJ; // yyyy/MM/dd
  final String endJ;
  final String startG; // yyyy-MM-dd
  final String endG;

  /// عنوان فارسی با ارقام فارسی: «سال مالی ۱۴۰۵».
  String get titleFa => 'سال مالی ${_toPersianDigits(jalaliYear)}';

  /// سال مالی جاری: ۱ فروردین تا پایان اسفند همان سال.
  /// پایان اسفند سال کبیسه ۳۰ و غیرکبیسه ۲۹ است (از خود shamsi_date).
  factory FiscalYearRange.current() {
    final now = Jalali.now();
    final y = now.year;
    final start = Jalali(y, 1, 1);
    final endMonthLen = Jalali(y, 12, 1).monthLength;
    final end = Jalali(y, 12, endMonthLen);
    return FiscalYearRange._(
      y,
      _formatJ(start),
      _formatJ(end),
      _formatG(start.toDateTime()),
      _formatG(end.toDateTime()),
    );
  }

  static String _formatJ(Jalali j) =>
      '${j.year.toString().padLeft(4, '0')}'
      '/${j.month.toString().padLeft(2, '0')}'
      '/${j.day.toString().padLeft(2, '0')}';

  static String _formatG(DateTime g) =>
      '${g.year.toString().padLeft(4, '0')}'
      '-${g.month.toString().padLeft(2, '0')}'
      '-${g.day.toString().padLeft(2, '0')}';
}

/// ردیف نقش RBAC پیش‌فرض.
class SeedRole {
  const SeedRole(this.nameFa, this.permissionsJson);

  final String nameFa;
  final String permissionsJson; // [{"module":"...","actions":["..."]}]
}

/// سازنده JSON مجوزها — فرم compact و پایدار برای مقایسه تست.
String buildPermissionsJson(Map<String, List<String>> moduleActions) {
  final entries = moduleActions.entries.map((e) {
    final actions = e.value.map((a) => '"$a"').join(',');
    return '{"module":"${e.key}","actions":[$actions]}';
  }).join(',');
  return '[$entries]';
}

const List<String> kAllModules = [
  'dashboard',
  'products',
  'sales',
  'purchases',
  'warehouse',
  'parties',
  'treasury',
  'checks',
  'accounting',
  'tax',
  'reports',
  'settings',
  'security',
  'backup',
];

const List<String> kAllActions = [
  'view',
  'create',
  'confirm',
  'delete',
  'export',
];

/// نقش‌های پیش‌فرض طبق §۴.۱: مدیر، حسابدار، انباردار، فروشنده.
List<SeedRole> defaultRoles() {
  // مدیر: همه ماژول‌ها، همه اقدام‌ها
  final admin = SeedRole('مدیر', buildPermissionsJson({
    for (final m in kAllModules) m: kAllActions,
  }));

  // حسابدار: مالی/خزانه/گزارش بدون حذف و تنظیمات امنیتی
  final accountant = SeedRole('حسابدار', buildPermissionsJson({
    'dashboard': kAllActions,
    'accounting': kAllActions,
    'tax': kAllActions,
    'treasury': kAllActions,
    'checks': kAllActions,
    'reports': kAllActions,
    'parties': ['view', 'create', 'export'],
    'products': ['view', 'export'],
    'sales': ['view', 'export'],
    'purchases': ['view', 'export'],
    'warehouse': ['view', 'export'],
    'backup': ['view', 'create', 'export'],
  }));

  // انباردار: انبار و کالا و خرید، بدون حسابداری
  final warehouseKeeper = SeedRole('انباردار', buildPermissionsJson({
    'dashboard': ['view'],
    'warehouse': kAllActions,
    'products': kAllActions,
    'purchases': ['view', 'create', 'confirm'],
    'sales': ['view'],
    'reports': ['view', 'export'],
  }));

  // فروشنده: فقط فروش و مشتری و مشاهده کالا
  final seller = SeedRole('فروشنده', buildPermissionsJson({
    'dashboard': ['view'],
    'sales': ['view', 'create'],
    'parties': ['view', 'create'],
    'products': ['view'],
    'treasury': ['view', 'create'],
  }));

  return [admin, accountant, warehouseKeeper, seller];
}

/// hash نمک‌دار با SHA-256 تکرارشونده — فرمت خودتوضیح (چهار بخش با جداکننده
/// دلار): sha256، تکرارها، نمک، hash نهایی. سرویس احراز هویت (T15) همین
/// فرمت را verify می‌کند و در صورت نیاز به الگوریتم قوی‌تر مهاجرت می‌دهد
/// (فرمت اجازه می‌دهد).
String hashPassword(String password, {String? salt, int iterations = 1024}) {
  final s = salt ??
      (DateTime.now().microsecondsSinceEpoch.toRadixString(16) +
          password.hashCode.toRadixString(16));
  var digest = crypto.sha256.convert(utf8.encode('${s}_$password'));
  for (var i = 1; i < iterations; i++) {
    digest = crypto.sha256.convert(digest.bytes);
  }
  return 'sha256\$$iterations\$$s\$${digest.toString()}';
}

/// تبدیل عدد به رشته با ارقام فارسی.
String _toPersianDigits(Object number) {
  const fa = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
  return number
      .toString()
      .split('')
      .map((ch) => int.tryParse(ch) == null ? ch : fa[int.parse(ch)])
      .join();
}

/// نرخ مالیات بر ارزش افزوده پیش‌فرض (تسک T12 — §۹ سند طراحی).
/// مأخذ: بند «ر» تبصره (۶) قانون بودجه سال ۱۴۰۳ — نرخ مالیات موضوع ماده ۷
/// قانون مالیات‌های مستقیم از ۹٪ به ۱۰٪ افزایش یافته و در سال‌های ۱۴۰۴ و
/// ۱۴۰۵ نیز برابر ۱۰٪ برقرار است.
/// هشدار الزامی §۹: این مقدار قابل تنظیم است و پیش از استفاده باید با
/// آخرین مصوبه قانونی مقایسه شود.
const Map<String, Object?> seedVatRate = {
  'name_fa': 'مالیات و عوارض ارزش افزوده (نرخ عمومی)',
  'rate_percent': 10.0,
  'kind': 'vat',
  'from_date': '1403/01/01',
  'is_default': true,
  'note': 'قابل تنظیم — مبنای اولیه: ۱۰٪ طبق قانون بودجه ۱۴۰۳ (بند «ر» '
      'تبصره ۶) که در ۱۴۰۴ و ۱۴۰۵ نیز برقرار است؛ پیش از استفاده با آخرین '
      'مصوبه قانونی به‌روزرسانی کنید.',
};

/// انواع سند با شماره‌گذاری سالانه — طبق ستون doc_type سند طراحی §۴.۵.
const List<String> kNumberedDocTypes = [
  'sales_invoice',
  'purchase_invoice',
  'pre_invoice_sales',
  'pre_invoice_purchase',
  'order_sales',
  'order_purchase',
  'sales_return',
  'purchase_return',
  'opening_stock',
  'adjustment_in',
  'adjustment_out',
  'transfer',
];

/// کران‌های شماره‌گذاری برای سال مالی داده‌شده.
/// خروجی: scope → (prefix, padding). شماره از ۱ شروع می‌شود.
Map<String, (String?, int)> seedNumberScopes(FiscalYearRange fy) {
  final y = fy.jalaliYear.toString();
  final scopes = <String, (String?, int)>{
    for (final t in kNumberedDocTypes) '$t:$y': (null, 5),
    'voucher:$y': (null, 5),
    'payment_receipt:$y': ('REC', 5),
    'payment_issued:$y': ('PAY', 5),
    'stock_move': (null, 7), // سراسری — مستقل از سال مالی
  };
  return scopes;
}
