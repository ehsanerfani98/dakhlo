// تست Money (ریال صحیح) — تسک T14
// پوشش: تبدیل تومان/ریال، محاسبات دقیق BigInt، قواعد گرد کردن، درصد و
// نسبت کسری، تخصیص مساوی/وزنی بدون از دست رفتن یک ریال، اعداد مرزی
// (صفر، یک، منفی، بزرگ) و سرریز int64 — طبق قاعده §۱۱ استاندارد تست.
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabinoo/core/money/money.dart';

void main() {
  group('سازنده‌ها و تبدیل تومان/ریال', () {
    test('ریال همان مقدار ذخیره می‌شود', () {
      expect(Money.fromRial(12345).rials, 12345);
    });

    test('تومان به ریال دقیقاً ×۱۰ است (بدون خطای گرد کردن)', () {
      expect(Money.fromToman(1234).rials, 12340);
      expect(Money.fromToman(0).rials, 0);
      expect(Money.fromToman(-25).rials, -250);
    });

    test('ریال به تومان با سه قاعده گرد کردن', () {
      final m = Money.fromRial(12345); // ۱۲۳۴.۵ تومان
      expect(m.inToman(rule: RoundRule.floor), 1234);
      expect(m.inToman(rule: RoundRule.ceil), 1235);
      expect(m.inToman(rule: RoundRule.nearest), 1235);
    });

    test('ریال به تومان برای عدد فرد — نصف به دور از صفر', () {
      expect(Money.fromRial(12341).inToman(), 1234); // ۱۲۳۴.۱ → ۱۲۳۴
      expect(Money.fromRial(-12345).inToman(), -1235); // دور از صفر
    });
  });

  group('محاسبات دقیق', () {
    test('جمع و کسر — دقیق و بدون اعشار', () {
      final a = Money.fromRial(1000000);
      final b = Money.fromRial(999999);
      expect((a + b).rials, 1999999);
      expect((a - b).rials, 1);
      expect((a - a).isZero, isTrue);
    });

    test('ضریب صحیح — قیمت × تعداد', () {
      expect((Money.fromRial(12345) * 12).rials, 148140);
      expect((Money.fromRial(12345) * -1).rials, -12345);
      expect((Money.fromRial(12345) * 0).isZero, isTrue);
    });

    test('علامت منفی و قدرمطلق', () {
      final m = Money.fromRial(-500);
      expect(m.isNegative, isTrue);
      expect(m.abs().rials, 500);
      expect((-m).rials, 500);
      expect(m.sign, -1);
    });

    test('مقایسه و برابری', () {
      expect(Money.fromRial(100), Money.fromRial(100));
      expect(Money.fromRial(100).hashCode, Money.fromRial(100).hashCode);
      expect(Money.fromRial(100) > Money.fromRial(99), isTrue);
      expect(Money.fromRial(-1) < const Money.zero(), isTrue);
      expect(
        Money.fromRial(5).compareTo(Money.fromRial(5)),
        0,
      );
    });

    test('جمع فهرست — sum استاتیک', () {
      expect(
        Money.sum([
          Money.fromRial(100),
          Money.fromRial(200),
          Money.fromRial(300),
        ]).rials,
        600,
      );
      expect(Money.sum([]).isZero, isTrue);
    });

    test('اعداد بزرگ — تریلیون ریال بدون خطا', () {
      final big = Money.fromRial(1000000000000000); // ۱۰¹⁵ ریال
      expect((big + big).rials, 2000000000000000);
      expect(big.formatFa(), '۱,۰۰۰,۰۰۰,۰۰۰,۰۰۰,۰۰۰ ریال');
    });

    test('سرریز int64 با پیام فارسی رد می‌شود', () {
      final nearMax = Money.fromRial(9223372036854775807 ~/ 2 + 1);
      expect(
        () => nearMax + nearMax,
        throwsArgumentError,
      );
    });
  });

  group('درصد و نسبت کسری (دقیق، بدون دوبل)', () {
    test('مالیات ۱۰٪ — نیم‌گرد به دور از صفر', () {
      expect(Money.fromRial(34567).percent(10).rials, 3457); // 3456.7
      expect(Money.fromRial(34565).percent(10).rials, 3457); // 3456.5
      expect(Money.fromRial(34564).percent(10).rials, 3456); // 3456.4
    });

    test('درصد اعشاری ۹.۵٪', () {
      expect(Money.fromRial(100000).percent(9.5).rials, 9500);
    });

    test('درصد روی مبلغ منفی — علامت حفظ می‌شود', () {
      expect(Money.fromRial(-34567).percent(10).rials, -3457);
    });

    test('نسبت کسری — تقسیم ۱۰۰۰ بین ۳ به نسبت ۱/۱/۱', () {
      final parts =
          Money.fromRial(1000).multiplyByRatio(1, 3).rials; // 333.33 → 333
      expect(parts, 333);
    });

    test('مخالف صفر رد می‌شود', () {
      expect(
        () => Money.fromRial(100).multiplyByRatio(1, 0),
        throwsArgumentError,
      );
    });

    test('ضریب اعشاری scaled با قواعد گرد کردن', () {
      final m = Money.fromRial(100);
      expect(m.scaled(1.5).rials, 150);
      expect(m.scaled(0.375).rials, 38); // ۳۷.۵ → نزدیک‌ترین (دور از صفر)
      expect(m.scaled(0.375, rule: RoundRule.floor).rials, 37);
      expect(m.scaled(0.375, rule: RoundRule.ceil).rials, 38);
      expect(m.scaled(-1.25).rials, -125);
    });
  });

  group('تقسیم مساوی — split', () {
    test('۱۰۰ در ۳ بخش → ۳۴+۳۳+۳۳ (مجموع دقیق ۱۰۰)', () {
      final parts = Money.fromRial(100).split(3);
      expect(parts.map((p) => p.rials), [34, 33, 33]);
      expect(Money.sum(parts).rials, 100);
    });

    test('مبلغ منفی — ۱۰۰− در ۳ بخش → −۳۴−۳۳−۳۳', () {
      final parts = Money.fromRial(-100).split(3);
      expect(parts.map((p) => p.rials), [-34, -33, -33]);
      expect(Money.sum(parts).rials, -100);
    });

    test('تقسیم بی‌باقیمانده', () {
      final parts = Money.fromRial(90).split(3);
      expect(parts.map((p) => p.rials), [30, 30, 30]);
    });

    test('بخش صفر یا منفی رد می‌شود', () {
      expect(() => Money.fromRial(100).split(0), throwsArgumentError);
      expect(() => Money.fromRial(100).split(-2), throwsArgumentError);
    });
  });

  group('تخصیص وزنی — allocateByWeight (باقیمانده بزرگ)', () {
    test('۱۰۰ با وزن [۱,۱,۱] → ۳۴،۳۳،۳۳', () {
      final parts = Money.fromRial(100).allocateByWeight([1, 1, 1]);
      expect(parts.map((p) => p.rials), [34, 33, 33]);
      expect(Money.sum(parts).rials, 100);
    });

    test('۱۰۰ با وزن [۲,۱] → ۶۷،۳۳', () {
      final parts = Money.fromRial(100).allocateByWeight([2, 1]);
      expect(parts.map((p) => p.rials), [67, 33]);
    });

    test('مبلغ ۷ با وزن [۱,۳] → ۲،۵ (مجموع دقیق ۷)', () {
      final parts = Money.fromRial(7).allocateByWeight([1, 3]);
      expect(parts.map((p) => p.rials), [2, 5]);
      expect(Money.sum(parts).rials, 7);
    });

    test('مبلغ ۵ بین ۴ وزن مساوی → ۲،۱،۱،۱', () {
      final parts = Money.fromRial(5).allocateByWeight([1, 1, 1, 1]);
      expect(parts.map((p) => p.rials), [2, 1, 1, 1]);
      expect(Money.sum(parts).rials, 5);
    });

    test('وزن صفر → سهم صفر؛ مجموع همچنان دقیق', () {
      final parts = Money.fromRial(100).allocateByWeight([0, 3, 1]);
      expect(parts.map((p) => p.rials), [0, 75, 25]);
      expect(Money.sum(parts).rials, 100);
    });

    test('مبلغ منفی — مجموع دقیق حفظ می‌شود', () {
      final parts = Money.fromRial(-100).allocateByWeight([2, 1]);
      expect(Money.sum(parts).rials, -100);
      expect(parts.every((p) => p.rials <= 0), isTrue);
    });

    test('سناریوی مالیات چندردیفی — تخصیص معکوس دقیق', () {
      // فاکتور با ردیف‌های ۳۵۰۰۰ و ۶۵۰۰۰ و مالیات کل ۱۰۰۰۰:
      // تخصیص به نسبت ارزش هر ردیف
      final tax = Money.fromRial(10000).allocateByWeight([35000, 65000]);
      expect(Money.sum(tax).rials, 10000);
      expect(tax[0].rials, 3500);
      expect(tax[1].rials, 6500);
    });

    test('ورودی نامعتبر رد می‌شود', () {
      expect(
        () => Money.fromRial(100).allocateByWeight([]),
        throwsArgumentError,
      );
      expect(
        () => Money.fromRial(100).allocateByWeight([1, -1]),
        throwsArgumentError,
      );
      expect(
        () => Money.fromRial(100).allocateByWeight([0, 0]),
        throwsArgumentError,
      );
    });
  });

  group('نمایش', () {
    test('نمایش فارسی با جداکننده و ارقام فارسی', () {
      expect(Money.fromRial(1234567).formatFa(), '۱,۲۳۴,۵۶۷ ریال');
      expect(Money.fromRial(-98765).formatFa(), '-۹۸,۷۶۵ ریال');
      expect(Money.fromRial(5).formatFa(currency: 'تومان'), '۵ تومان');
    });

    test('نمایش لاتین گروه‌بندی‌شده', () {
      expect(Money.fromRial(1234567).formatted, '1,234,567');
    });
  });

  group('max/min', () {
    test('انتخاب بزرگ‌تر و کوچک‌تر', () {
      final a = Money.fromRial(100);
      final b = Money.fromRial(-100);
      expect(a.max(b), a);
      expect(a.min(b), b);
    });
  });
}
