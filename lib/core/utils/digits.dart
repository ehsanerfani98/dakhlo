/// تبدیل ارقام فارسی/عربی/انگلیسی و گروه‌بندی سه‌رقمی — نسخه خالص.
///
/// این فایل عمداً وابستگی Flutter ندارد تا در لایه domain (قاعده §۲ سند
/// طراحی: «domain هرگز Flutter را import نمی‌کند») قابل استفاده باشد.
/// نسخه UI با InputFormatter در `core/utils/persian_formatters.dart` باقی
/// می‌ماند و پس از سوئیچ ماژول‌ها (فاز M3) از اینجا re-export می‌شود.
library;

class Digits {
  Digits._();

  static const List<String> _en = [
    '0',
    '1',
    '2',
    '3',
    '4',
    '5',
    '6',
    '7',
    '8',
    '9',
  ];
  static const List<String> _fa = [
    '۰',
    '۱',
    '۲',
    '۳',
    '۴',
    '۵',
    '۶',
    '۷',
    '۸',
    '۹',
  ];
  static const List<String> _ar = [
    '٠',
    '١',
    '٢',
    '٣',
    '٤',
    '٥',
    '٦',
    '٧',
    '٨',
    '٩',
  ];

  /// ارقام انگلیسی → فارسی (نمایش به کاربر).
  static String toPersian(String input) {
    final buffer = StringBuffer();
    for (final ch in input.split('')) {
      final i = _en.indexOf(ch);
      buffer.write(i >= 0 ? _fa[i] : ch);
    }
    return buffer.toString();
  }

  /// ارقام فارسی/عربی → انگلیسی (پارس ورودی‌ها).
  static String toEnglish(String input) {
    final buffer = StringBuffer();
    for (final ch in input.split('')) {
      var i = _fa.indexOf(ch);
      if (i < 0) i = _ar.indexOf(ch);
      buffer.write(i >= 0 ? _en[i] : ch);
    }
    return buffer.toString();
  }

  /// جداکننده سه‌رقمی با ارقام لاتین: 1234567 → «1,234,567».
  /// ورودی منفی علامت را حفظ می‌کند.
  static String groupThousands(int value) {
    final isNegative = value < 0;
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      final reverseIndex = digits.length - i;
      buffer.write(digits[i]);
      if (reverseIndex > 1 && reverseIndex % 3 == 1) {
        buffer.write(',');
      }
    }
    return isNegative ? '-${buffer.toString()}' : buffer.toString();
  }

  /// حذف جداکننده‌ها و تبدیل به عدد — خالی/نامعتبر → null.
  static int? tryParseAmount(String raw) {
    final cleaned = toEnglish(raw).replaceAll(RegExp(r'[^0-9]'), '');
    if (cleaned.isEmpty) return null;
    return int.tryParse(cleaned);
  }
}
