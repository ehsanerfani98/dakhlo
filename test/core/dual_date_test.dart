// تست DualDate (تاریخ دوگانه) — تسک T14
// پوشش: تبدیل‌های میلادی↔شمسی، قالب ذخیره‌سازی استاندارد، پارس و خطای
// فارسی، سال کبیسه، مرزهای سال، مقایسه رشته‌ای == زمانی، بازه‌ها.
import 'package:flutter_test/flutter_test.dart';
import 'package:shamsi_date/shamsi_date.dart';

import 'package:hesabinoo/core/date/dual_date.dart';

void main() {
  group('تبدیل DateTime ↔ شمسی', () {
    test('آغاز سال ۱۴۰۵ = ۲۱ مارس ۲۰۲۶', () {
      final d = DualDate.fromDateTime(DateTime(2026, 3, 21));
      expect(d.textJ, '1405/01/01');
      expect(d.textG, '2026-03-21');
    });

    test('آغاز سال ۱۴۰۳ = ۲۰ مارس ۲۰۲۴', () {
      final d = DualDate.fromDateTime(DateTime(2024, 3, 20));
      expect(d.textJ, '1403/01/01');
    });

    test('پایان اسفند ۱۴۰۳ (کبیسه، ۳۰ روز) = ۲۰ مارس ۲۰۲۵', () {
      final d = DualDate.fromJalaliText('1403/12/30');
      expect(d.textG, '2025-03-20');
      expect(d.textJ, '1403/12/30');
    });

    test('پایان اسفند ۱۴۰۴ (غیرکبیسه، ۲۹ روز) = ۲۰ مارس ۲۰۲۶', () {
      final d = DualDate.fromJalaliText('1404/12/29');
      expect(d.textG, '2026-03-20');
    });

    test('میان سال — ۱۲ مرداد ۱۴۰۵', () {
      final d = DualDate.fromJalaliText('1405/05/12');
      expect(d.jalali.month, 5);
      expect(d.jalali.day, 12);
    });

    test('ساعت نادیده گرفته می‌شود — dateOnly', () {
      final d = DualDate.fromDateTime(
        DateTime(2026, 3, 21, 15, 42),
      );
      expect(d.gregorian.hour, 0);
      expect(d.gregorian.minute, 0);
    });

    test('epoch میلی‌ثانیه — معادل DateTime', () {
      final ms = DateTime(2026, 12, 20).millisecondsSinceEpoch;
      final d = DualDate.fromEpochMs(ms);
      expect(d.textG, '2026-12-20');
      expect(d.jalaliYear, 1405);
    });

    test('jalaliYear استخراج می‌شود', () {
      expect(
        DualDate.fromDateTime(DateTime(2026, 12, 20)).jalaliYear,
        1405,
      );
      expect(
        DualDate.fromDateTime(DateTime(2026, 3, 21)).jalaliYear,
        1405,
      );
      expect(
        DualDate.fromDateTime(DateTime(2026, 3, 20)).jalaliYear,
        1404,
      );
    });
  });

  group('پارس متن و خطای فارسی', () {
    test('پارس میلادی استاندارد', () {
      final d = DualDate.fromGregorianText('2026-03-21');
      expect(d.textJ, '1405/01/01');
    });

    test('پارس شمسی با ارقام فارسی — نرمال‌سازی', () {
      final d = DualDate.fromJalaliText('۱۴۰۵/۰۱/۰۱');
      expect(d.textJ, '1405/01/01');
    });

    test('قالب غلط → خطای فارسی', () {
      expect(
        () => DualDate.fromJalaliText('1405-01-01'),
        throwsA(
          isA<DateParseException>().having(
            (e) => e.message,
            'message',
            contains('yyyy/MM/dd'),
          ),
        ),
      );
      expect(
        () => DualDate.fromGregorianText('۱۴۰۵/۰۱/۰۱'),
        throwsA(isA<DateParseException>()),
      );
      expect(
        () => DualDate.fromJalaliText('نان و پنیر'),
        throwsA(isA<DateParseException>()),
      );
    });

    test('روز نامعتبر در ماه → خطای فارسی', () {
      // اسفند ۱۴۰۴ غیرکبیسه است — روز ۳۰ وجود ندارد
      expect(
        () => DualDate.fromJalaliText('1404/12/30'),
        throwsA(
          isA<DateParseException>().having(
            (e) => e.message,
            'message',
            contains('نامعتبر'),
          ),
        ),
      );
      // ماه ۱۳ وجود ندارد
      expect(
        () => DualDate.fromJalaliText('1404/13/01'),
        throwsA(isA<DateParseException>()),
      );
    });

    test('roundtrip شمسی → میلادی → شمسی', () {
      for (final text in [
        '1403/01/01',
        '1403/12/30',
        '1404/06/31',
        '1405/07/30',
        '1405/12/29',
      ]) {
        final d = DualDate.fromJalaliText(text);
        expect(DualDate.fromJalaliText(d.textJ).textJ, text);
      }
    });

    test('roundtrip میلادی → شمسی → میلادی', () {
      for (final text in [
        '2024-03-20',
        '2025-03-20',
        '2026-03-21',
        '2026-12-20',
      ]) {
        final d = DualDate.fromGregorianText(text);
        expect(DualDate.fromGregorianText(d.textG).textG, text);
      }
    });
  });

  group('مقایسه', () {
    test('قبل/بعد/برابر', () {
      final a = DualDate.fromJalaliText('1405/01/01');
      final b = DualDate.fromJalaliText('1405/02/15');
      expect(a.isBefore(b), isTrue);
      expect(b.isAfter(a), isTrue);
      expect(a, DualDate.fromGregorianText('2026-03-21'));
    });

    test('مرز سال — اسفند ۱۴۰۴ قبل از فروردین ۱۴۰۵', () {
      final esfand = DualDate.fromJalaliText('1404/12/29');
      final farvardin = DualDate.fromJalaliText('1405/01/01');
      expect(esfand.isBefore(farvardin), isTrue);
    });

    test('مقایسه رشته‌ای ذخیره‌سازی معادل مقایسه زمانی است', () {
      const samples = [
        '1403/12/30',
        '1404/01/01',
        '1404/07/15',
        '1405/01/01',
        '1405/10/10',
      ];
      final lexicographic = [...samples]..sort();
      final chronological = [...samples]..sort((a, b) =>
          DualDate.fromJalaliText(a).compareTo(DualDate.fromJalaliText(b)));
      expect(lexicographic, chronological);
    });

    test('hashCode/== برای استفاده در Map', () {
      final a = DualDate.fromJalaliText('1405/05/12');
      final b = DualDate.fromJalaliText('1405/05/12');
      expect(identical(a, b), isFalse);
      expect(a.hashCode, b.hashCode);
      expect({a: 1}[b], 1);
    });
  });

  group('JalaliCalendars', () {
    test('کبیسه — ۱۴۰۳ کبیسه است، ۱۴۰۴ و ۱۴۰۵ نیست', () {
      expect(JalaliCalendars.isLeapJalaliYear(1403), isTrue);
      expect(JalaliCalendars.isLeapJalaliYear(1404), isFalse);
      expect(JalaliCalendars.isLeapJalaliYear(1405), isFalse);
    });

    test('طول ماه‌ها — شش ماه اول ۳۱ روز، پنج ماه بعدی ۳۰ روز', () {
      expect(JalaliCalendars.monthLength(1405, 1), 31);
      expect(JalaliCalendars.monthLength(1405, 6), 31);
      expect(JalaliCalendars.monthLength(1405, 7), 30);
      expect(JalaliCalendars.monthLength(1405, 11), 30);
      expect(JalaliCalendars.monthLength(1405, 12), 29);
      expect(JalaliCalendars.monthLength(1403, 12), 30);
    });

    test('سال جاری — هم‌خوان با shamsi_date', () {
      expect(JalaliCalendars.currentJalaliYear(), Jalali.now().year);
    });
  });

  group('JalaliDateRange', () {
    test('سال مالی کامل ۱۴۰۵ — از ۱ فروردین تا پایان اسفند', () {
      final range = JalaliDateRange.ofJalaliYear(1405);
      expect(range.start.textJ, '1405/01/01');
      expect(range.end.textJ, '1405/12/29');
      expect(range.days, 365);
    });

    test('سال مالی کبیسه ۱۴۰۳ — ۳۶۶ روز', () {
      final range = JalaliDateRange.ofJalaliYear(1403);
      expect(range.end.textJ, '1403/12/30');
      expect(range.days, 366);
    });

    test('contains — شامل مرزها', () {
      final range = JalaliDateRange(
        DualDate.fromJalaliText('1405/01/01'),
        DualDate.fromJalaliText('1405/12/29'),
      );
      expect(range.contains(DualDate.fromJalaliText('1405/06/31')), isTrue);
      expect(range.contains(range.start), isTrue);
      expect(range.contains(range.end), isTrue);
      expect(range.contains(DualDate.fromJalaliText('1404/12/29')), isFalse);
      expect(range.contains(DualDate.fromJalaliText('1406/01/01')), isFalse);
    });

    test('overlaps — دو بازه درهم‌رفته', () {
      final q1 = JalaliDateRange(
        DualDate.fromJalaliText('1405/01/01'),
        DualDate.fromJalaliText('1405/03/31'),
      );
      final q2 = JalaliDateRange(
        DualDate.fromJalaliText('1405/03/01'),
        DualDate.fromJalaliText('1405/06/31'),
      );
      final before = JalaliDateRange(
        DualDate.fromJalaliText('1404/01/01'),
        DualDate.fromJalaliText('1404/12/29'),
      );
      expect(q1.overlaps(q2), isTrue);
      expect(q1.overlaps(before), isFalse);
    });

    test('بازه وارونه رد می‌شود', () {
      expect(
        () => JalaliDateRange(
          DualDate.fromJalaliText('1405/06/01'),
          DualDate.fromJalaliText('1405/01/01'),
        ),
        throwsArgumentError,
      );
    });

    test('عنوان فارسی بازه', () {
      final range = JalaliDateRange.ofJalaliYear(1405);
      expect(range.titleFa, '۱۴۰۵/۰۱/۰۱ تا ۱۴۰۵/۱۲/۲۹');
    });
  });
}
