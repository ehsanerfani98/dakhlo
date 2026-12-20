// اعتبارسنجی‌های دامنه — تسک T14 (بخش مشترک با T32)
// طبق کامنت ستون checks.sayadi_id در Schema v3:
// «شناسه صیادی ۱۶ رقمی — اعتبارسنجی طول/رقم در دامنه (T14/T32)».
// این فایل خالص است — بدون Flutter.
library;

import '../utils/digits.dart';

/// اعتبارسنج شناسه صیادی چک.
///
/// شناسه صیادی یک عدد ۱۶ رقمی است که سامانه صیادی بانک مرکزی به هر چک
/// اختصاص می‌دهد. ورودی کاربر ممکن است با فاصله/خط‌تیره/ارقام فارسی تایپ
/// شود؛ [normalize] آن را به قالب ذخیره‌سازی (۱۶ رقم لاتین پیوسته)
/// می‌رساند و [validate] پیام فارسی خطا یا null می‌دهد.
class SayadiIdValidator {
  SayadiIdValidator._();

  /// طول قانونی شناسه صیادی.
  static const int length = 16;

  /// نرمال‌سازی ورودی: حذف فاصله/خط‌تیره، تبدیل ارقام فارسی/عربی.
  /// ورودی خالی → null (فیلد اختیاری است).
  static String? normalize(String? raw) {
    if (raw == null) return null;
    final cleaned = Digits.toEnglish(raw).replaceAll(RegExp(r'[\s\-]'), '');
    if (cleaned.isEmpty) return null;
    return cleaned;
  }

  /// اعتبارسنجی — خطای فارسی یا null (معتبر/خالی).
  ///
  /// [required]=true برای چک‌هایی که طبق قانون جدید شناسه صیادی دارند.
  static String? validate(String? raw, {bool required = false}) {
    final normalized = normalize(raw);
    if (normalized == null) {
      return required ? 'شناسه صیادی الزامی است' : null;
    }
    if (!RegExp(r'^\d+$').hasMatch(normalized)) {
      return 'شناسه صیادی باید فقط رقم باشد';
    }
    if (normalized.length != length) {
      return 'شناسه صیادی باید ${Digits.toPersian(length.toString())} رقم '
          'باشد (${Digits.toPersian(normalized.length.toString())} رقم وارد شده)';
    }
    return null;
  }

  /// اعتبارسنجی با پرتاب AppException — برای مسیر سرویس.
  static String requireValid(String? raw, {bool required = false}) {
    final error = validate(raw, required: required);
    if (error != null) {
      throw Exception(error); // فراخوانی‌کننده به AppError ترجمه می‌کند
    }
    return normalize(raw)!;
  }
}
