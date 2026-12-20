// ابزارهای کمکی مهاجرت داده v2→v3 — تسک T13
//
// داده‌های قدیمی زمان را به‌صورت epoch میلی‌ثانیه نگه می‌دارند؛ سیستم جدید
// تاریخ دوگانه می‌خواهد (میلادی yyyy-MM-dd برای محاسبه، شمسی yyyy/MM/dd
// برای نمایش — طبق تصمیم معماری §۶ سند طراحی). این ماژول تبدیل یک‌طرفه
// و قطعی epoch → (dateG, dateJ) را فراهم می‌کند.
//
// نکته منطقه‌زمانی: epoch با fromMillisecondsSinceEpoch به‌وقت محلی دستگاه
// تبدیل می‌شود تا «تاریخ روز ثبت» همان چیزی بماند که کاربر در نسخه ۲ دیده است.
library;

import 'package:shamsi_date/shamsi_date.dart';

/// تبدیل‌های تاریخ برای مهاجرت.
class MigrationDates {
  MigrationDates._();

  /// epoch میلی‌ثانیه → (dateG به شکل yyyy-MM-dd، dateJ به شکل yyyy/MM/dd
  /// با ارقام لاتین و صفر پیش‌برنده — قالب ذخیره‌سازی استاندارد سیستم جدید).
  static (String, String) fromEpochMs(int epochMs) =>
      fromDateTime(DateTime.fromMillisecondsSinceEpoch(epochMs));

  /// DateTime → (dateG، dateJ) با همان قالب‌بندی.
  static (String, String) fromDateTime(DateTime dt) {
    final j = Jalali.fromDateTime(dt);
    return (_formatG(dt), _formatJ(j));
  }

  /// epoch nullable → همان خروجی؛ ورودی null/غیرمجاز → null.
  static (String, String)? fromEpochMsOrNull(int? epochMs) {
    if (epochMs == null || epochMs <= 0) return null;
    try {
      return fromEpochMs(epochMs);
    } on Exception {
      return null;
    }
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

/// خطای مهاجرت داده — در هر جایی از تبدیل، پرتابِ آن کل تراکنش اتمی را
/// Rollback می‌کند (قاعده M2: «داده غلط وارد سیستم جدید نمی‌شود»).
class MigrationException implements Exception {
  MigrationException(this.message, {this.details = const {}});

  final String message;
  final Map<String, Object?> details;

  @override
  String toString() {
    final d = details.isEmpty
        ? ''
        : ' | جزئیات: ${details.entries.map((e) => '${e.key}=${e.value}').join('، ')}';
    return 'خطای مهاجرت v2→v3: $message$d';
  }
}
