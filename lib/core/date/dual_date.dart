// DualDate — تاریخ دوگانه میلادی + شمسی (تسک T14)
// طبق docs/ARCHITECTURE_DESIGN.md §۳ (core/date) و §۶ سند طراحی:
// «میلادی yyyy-MM-dd برای محاسبه و ذخیره، شمسی yyyy/MM/dd برای نمایش».
//
// قواعد:
// * قالب ذخیره‌سازی استاندارد: dateG = «yyyy-MM-dd»، dateJ = «yyyy/MM/dd»
//   هر دو با ارقام لاتین و صفر پیش‌برنده — چون صفر پیش‌برنده دارند،
//   مقایسه رشته‌ای (lexicographic) معادل مقایسه زمانی است؛ ستون‌های
//   date_g/date_j در همه جدول‌ها همین قالب را دارند.
// * نمایش فارسی فقط در لایه نمایش با ارقام فارسی انجام می‌شود.
// * این فایل خالص است (فقط shamsi_date) — بدون Flutter.
library;

import 'package:shamsi_date/shamsi_date.dart';

import '../utils/digits.dart';

/// خطای پارس تاریخ با پیام فارسی — ورودی خراب هرگز وارد سیستم نمی‌شود.
class DateParseException implements Exception {
  DateParseException(this.message);

  final String message;

  @override
  String toString() => 'خطای تاریخ: $message';
}

/// تاریخ دوگانه — یک لحظه (تاریخ) با دو نمای میلادی و شمسی.
/// تغییرناپذیر؛ برابری بر اساس تاریخ (بدون ساعت) است.
class DualDate implements Comparable<DualDate> {
  DualDate._(DateTime dt, this.jalali) : gregorian = _dateOnly(dt);

  /// از DateTime — ساعت/دقیقه نادیده گرفته می‌شود.
  factory DualDate.fromDateTime(DateTime dt) =>
      DualDate._(dt, Jalali.fromDateTime(dt));

  /// از epoch میلی‌ثانیه — به وقت محلی دستگاه تبدیل می‌شود.
  factory DualDate.fromEpochMs(int epochMs) =>
      DualDate.fromDateTime(DateTime.fromMillisecondsSinceEpoch(epochMs));

  factory DualDate.now() => DualDate.fromDateTime(DateTime.now());

  factory DualDate.fromJalali(Jalali j) => DualDate._(j.toDateTime(), j);

  /// از متن میلادی استاندارد «yyyy-MM-dd» — ارقام فارسی هم پذیرفته می‌شود.
  factory DualDate.fromGregorianText(String text) {
    final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$')
        .firstMatch(Digits.toEnglish(text.trim()));
    if (m == null) {
      throw DateParseException(
          'قالب تاریخ میلادی باید «yyyy-MM-dd» باشد: «$text»');
    }
    final y = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final d = int.parse(m.group(3)!);
    final dt = _tryDateTime(y, mo, d);
    if (dt == null) {
      throw DateParseException('تاریخ میلادی نامعتبر است: «$text»');
    }
    return DualDate.fromDateTime(dt);
  }

  /// از متن شمسی استاندارد «yyyy/MM/dd» — ارقام فارسی هم پذیرفته می‌شود.
  /// روز نامعتبر (مثل ۱۲/۳۰ در سال غیرکبیسه) خطا می‌دهد.
  factory DualDate.fromJalaliText(String text) {
    final m = RegExp(r'^(\d{4})/(\d{1,2})/(\d{1,2})$')
        .firstMatch(Digits.toEnglish(text.trim()));
    if (m == null) {
      throw DateParseException(
          'قالب تاریخ شمسی باید «yyyy/MM/dd» باشد: «$text»');
    }
    final y = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final d = int.parse(m.group(3)!);
    if (mo < 1 || mo > 12) {
      throw DateParseException('ماه شمسی باید ۱ تا ۱۲ باشد: «$text»');
    }
    if (d < 1 || d > Jalali(y, mo, 1).monthLength) {
      throw DateParseException('روز در ماه $mo سال $y نامعتبر است: «$text»');
    }
    return DualDate.fromJalali(Jalali(y, mo, d));
  }

  /// نمای میلادی (محاسبه/ذخیره) — ساعت صفر است.
  final DateTime gregorian;

  /// نمای شمسی (نمایش/گزارش).
  final Jalali jalali;

  // ---------- قالب‌های استاندارد ذخیره‌سازی ----------

  /// «yyyy-MM-dd» لاتین — ستون date_g.
  String get textG =>
      '${_pad(gregorian.year, 4)}-${_pad(gregorian.month, 2)}-${_pad(gregorian.day, 2)}';

  /// «yyyy/MM/dd» لاتین — ستون date_j.
  String get textJ =>
      '${_pad(jalali.year, 4)}/${_pad(jalali.month, 2)}/${_pad(jalali.day, 2)}';

  /// «yyyy/MM/dd» با ارقام فارسی — نمایش به کاربر.
  String get textJFa => Digits.toPersian(textJ);

  /// سال مالی شمسی این تاریخ.
  int get jalaliYear => jalali.year;

  /// epoch میلی‌ثانیه ابتدای روز به وقت محلی.
  int get epochMs => DateTime(gregorian.year, gregorian.month, gregorian.day)
      .millisecondsSinceEpoch;

  // ---------- مقایسه ----------

  @override
  int compareTo(DualDate other) => gregorian.compareTo(other.gregorian);

  bool isBefore(DualDate other) => compareTo(other) < 0;
  bool isAfter(DualDate other) => compareTo(other) > 0;
  bool get isToday => this == DualDate.now();

  @override
  bool operator ==(Object other) =>
      other is DualDate && other.gregorian == gregorian;

  @override
  int get hashCode => gregorian.hashCode;

  @override
  String toString() => 'DualDate($textG | $textJ)';

  // ---------- ابزارهای کمکی ----------

  static DateTime? _tryDateTime(int y, int m, int d) {
    try {
      return DateTime(y, m, d);
    } on Exception {
      return null;
    }
  }

  static DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static String _pad(int value, int width) =>
      value.toString().padLeft(width, '0');
}

/// ابزار تقویم شمسی — خالص، برای محاسبات مالی/انبار.
class JalaliCalendars {
  JalaliCalendars._();

  /// طول ماه شمسی (۱ تا ۳۱) — اسفند سال کبیسه ۳۰ روز است.
  static int monthLength(int jalaliYear, int jalaliMonth) =>
      Jalali(jalaliYear, jalaliMonth, 1).monthLength;

  /// کبیسه بودن سال شمسی (اسفند ۳۰ روز).
  static bool isLeapJalaliYear(int jalaliYear) =>
      Jalali(jalaliYear, 12, 1).monthLength == 30;

  /// سال شمسیِ یک تاریخ میلادی.
  static int jalaliYearOf(DateTime dt) => Jalali.fromDateTime(dt).year;

  /// سال مالی جاری بر اساس امروز دستگاه.
  static int currentJalaliYear() => Jalali.now().year;

  /// مقایسه دو متن تاریخ استاندارد سیستم (صفر پیش‌برنده) — چون قالب
  /// ذخیره‌سازی یکنواخت است، مقایسه رشته‌ای معادل مقایسه زمانی است.
  static int compareStoredJalali(String a, String b) => a.compareTo(b);
}

/// بازه تاریخ شمسی — فیلترهای گزارش، دوره‌های مالی و سررسیدها.
class JalaliDateRange {
  JalaliDateRange._(this.start, this.end);

  /// [start] نباید بعد از [end] باشد — خطای فارسی.
  factory JalaliDateRange(DualDate start, DualDate end) {
    if (start.isAfter(end)) {
      throw ArgumentError.value(
          end.textJ, 'end', 'ابتدای بازه نمی‌تواند بعد از پایان باشد');
    }
    return JalaliDateRange._(start, end);
  }

  /// سال مالی کامل یک سال شمسی: ۱ فروردین تا پایان اسفند (کبیسه ۳۰).
  factory JalaliDateRange.ofJalaliYear(int jalaliYear) {
    final endMonthLen = JalaliCalendars.monthLength(jalaliYear, 12);
    return JalaliDateRange(
      DualDate.fromJalaliText('$jalaliYear/01/01'),
      DualDate.fromJalaliText('$jalaliYear/12/$endMonthLen'),
    );
  }

  final DualDate start;
  final DualDate end;

  /// طول بازه به روز (شامل هر دو سر).
  int get days => end.gregorian.difference(start.gregorian).inDays + 1;

  /// آیا [date] در بازه است (شامل مرزها).
  bool contains(DualDate date) => !date.isBefore(start) && !date.isAfter(end);

  /// هم‌پوشانی دو بازه (شامل تماس مرزی).
  bool overlaps(JalaliDateRange other) =>
      !end.isBefore(other.start) && !other.end.isBefore(start);

  /// عنوان فارسی بازه با ارقام فارسی: «۱۴۰۵/۰۱/۰۱ تا ۱۴۰۵/۱۲/۲۹».
  String get titleFa => '${start.textJFa} تا ${end.textJFa}';

  @override
  String toString() => 'JalaliDateRange(${start.textJ}..${end.textJ})';
}
