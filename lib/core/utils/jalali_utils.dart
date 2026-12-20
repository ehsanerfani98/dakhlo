import 'package:shamsi_date/shamsi_date.dart';
import 'persian_formatters.dart';

class JalaliUtils {
  static String formatDate(DateTime dateTime) {
    final j = Jalali.fromDateTime(dateTime);
    final f = j.formatter;
    return PersianFormatters.toPersianDigits('${f.yyyy}/${f.mm}/${f.dd}');
  }

  static String formatDateTime(DateTime dateTime) {
    final j = Jalali.fromDateTime(dateTime);
    final f = j.formatter;
    final hour = dateTime.hour.toString().padLeft(2, '0');
    final minute = dateTime.minute.toString().padLeft(2, '0');
    return PersianFormatters.toPersianDigits(
      '${f.yyyy}/${f.mm}/${f.dd} - $hour:$minute',
    );
  }

  static String formatReadableToday() {
    final j = Jalali.now();
    final f = j.formatter;
    return PersianFormatters.toPersianDigits(
        '${f.wN} ${f.d} ${f.mN} ${f.yyyy}');
  }

  static bool isSameJalaliDay(DateTime a, DateTime b) {
    final ja = Jalali.fromDateTime(a);
    final jb = Jalali.fromDateTime(b);
    return ja.year == jb.year && ja.month == jb.month && ja.day == jb.day;
  }

  static bool isSameJalaliMonth(DateTime a, DateTime b) {
    final ja = Jalali.fromDateTime(a);
    final jb = Jalali.fromDateTime(b);
    return ja.year == jb.year && ja.month == jb.month;
  }
}
