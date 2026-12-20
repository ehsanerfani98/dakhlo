import 'package:flutter/services.dart';

class PersianFormatters {
  static const _englishDigits = [
    '0',
    '1',
    '2',
    '3',
    '4',
    '5',
    '6',
    '7',
    '8',
    '9'
  ];
  static const _persianDigits = [
    '۰',
    '۱',
    '۲',
    '۳',
    '۴',
    '۵',
    '۶',
    '۷',
    '۸',
    '۹'
  ];
  static const _arabicDigits = [
    '٠',
    '١',
    '٢',
    '٣',
    '٤',
    '٥',
    '٦',
    '٧',
    '٨',
    '٩'
  ];

  /// تبدیل اعداد انگلیسی به فارسی
  static String toPersianDigits(String input) {
    var result = input;
    for (var i = 0; i < 10; i++) {
      result = result.replaceAll(_englishDigits[i], _persianDigits[i]);
    }
    return result;
  }

  /// تبدیل اعداد فارسی و عربی به انگلیسی (برای پارس کردن ورودی‌ها)
  static String toEnglishDigits(String input) {
    var result = input;
    for (var i = 0; i < 10; i++) {
      result = result.replaceAll(_persianDigits[i], _englishDigits[i]);
      result = result.replaceAll(_arabicDigits[i], _englishDigits[i]);
    }
    return result;
  }

  /// جداکننده سه‌رقمی با ارقام فارسی
  static String formatNumber(num value) {
    final isNegative = value < 0;
    final digits = value.abs().round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      final reverseIndex = digits.length - i;
      buffer.write(digits[i]);
      if (reverseIndex > 1 && reverseIndex % 3 == 1) {
        buffer.write(',');
      }
    }
    final formatted = toPersianDigits(buffer.toString());
    return isNegative ? '-$formatted' : formatted;
  }

  /// قالب‌بندی مبلغ همراه با واحد پول (تومان یا ریال)
  static String formatMoney(num value, {String currency = 'تومان'}) {
    return '${formatNumber(value)} $currency';
  }

  /// پارس کردن عدد از متن دارای کاما و ارقام فارسی
  static int parseInt(String raw) {
    final cleaned = toEnglishDigits(raw).replaceAll(RegExp(r'[^0-9]'), '');
    if (cleaned.isEmpty) return 0;
    return int.tryParse(cleaned) ?? 0;
  }
}

/// جداکننده سه‌رقمی خودکار هنگام تایپ قیمت در فیلدهای ورودی
class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digitsOnly = PersianFormatters.toEnglishDigits(newValue.text)
        .replaceAll(RegExp(r'[^0-9]'), '');

    if (digitsOnly.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final number = int.tryParse(digitsOnly) ?? 0;
    final formatted = PersianFormatters.formatNumber(number);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
