// Money — مقدار پول با مبنا «ریال صحیح» (تسک T14)
// طبق docs/ARCHITECTURE_DESIGN.md §۳ (core/money) و §۱۱ استاندارد کدنویسی.
//
// قواعد پولی سیستم (بدون استثنا):
// * همه مبالغ در DB و domain به «ریال صحیح» ذخیره/محاسبه می‌شوند —
//   هیچ اعشاری، هیچ دوبل؛ جمع و کسر دقیق است و خطای گرد کردن دوطرفه ندارد.
// * تومان فقط در لبه UI است: ورودی کاربر تومان ← ×۱۰ دقیق؛ نمایش به تومان
//   با RoundRule و «فقط برای نمایش».
// * تقسیم‌ها (تخفیف ردیفی، مالیات چند ردیفی، اقساط) با تخصیص «باقیمانده
//   بزرگ» انجام می‌شود تا مجموع اجزا دقیقاً برابر کل بماند (قاعده توازن).
//
// این فایل خالص است: هیچ import ای از Flutter ندارد.
library;

import '../utils/digits.dart';

/// قاعده گرد کردن مبالغ.
///
/// [nearest] در حالت نصف، به سمت «دور از صفر» گرد می‌کند (قرارداد مالی
/// رایج): 2.5→3 و -2.5→-3. [floor]/[ceil] نسبت به علامت عدد رفتار
/// استاندارد ریاضی دارند (floor به سمت بی‌نهایت منفی).
enum RoundRule { floor, ceil, nearest }

/// مقدار پول — تغییرناپذیر، بر مبنای ریال صحیح.
class Money implements Comparable<Money> {
  const Money._(this.rials);

  /// مقدار درونی: تعداد ریال (می‌تواند منفی باشد — جهت بدهکار/بستانکار
  /// توسط معنی ستون/حساب مشخص می‌شود، نه علامت Money).
  final int rials;

  // ---------- سازنده‌ها ----------

  const Money.zero() : rials = 0;

  /// از ریال — مسیر اصلی همه لایه‌ها.
  factory Money.fromRial(int rials) => Money._(rials);

  /// از تومان (ورودی کاربر) — ×۱۰ دقیق، بدون گرد کردن.
  factory Money.fromToman(int tomans) =>
      Money._(_checked(BigInt.from(tomans) * BigInt.from(10)));

  /// جمع فهرست مبالغ.
  static Money sum(Iterable<Money> items) =>
      items.fold(const Money.zero(), (a, b) => a + b);

  // ---------- خواندن ----------

  /// مقدار تومان معادل — فقط برای نمایش؛ گرد شدن طبق [rule]
  /// (هر ریال ۰.۱ تومان است؛ ۱۲۳۴۵ ریال با nearest = ۱۲۳۵ تومان).
  int inToman({RoundRule rule = RoundRule.nearest}) => _divideSigned(
        BigInt.from(rials),
        BigInt.from(10),
        rule,
        sign: rials < 0 ? -1 : 1,
      );

  bool get isZero => rials == 0;
  bool get isPositive => rials > 0;
  bool get isNegative => rials < 0;
  int get sign => rials.sign;

  // ---------- محاسبه دقیق ----------

  Money operator +(Money other) =>
      Money._(_checked(BigInt.from(rials) + BigInt.from(other.rials)));

  Money operator -(Money other) =>
      Money._(_checked(BigInt.from(rials) - BigInt.from(other.rials)));

  Money operator -() => Money._(-rials);

  /// ضریب صحیح — دقیق (مثلاً قیمت واحد × تعداد).
  Money operator *(int factor) =>
      Money._(_checked(BigInt.from(rials) * BigInt.from(factor)));

  /// ضریب اعشاری — گرد کردن طبق [rule]. برای نسبت‌های «دقیق» از
  /// [multiplyByRatio] استفاده کنید (بدون خطای ممیز شناور).
  Money scaled(double factor, {RoundRule rule = RoundRule.nearest}) {
    if (factor.isNaN || factor.isInfinite) {
      throw ArgumentError.value(factor, 'factor', 'ضریب نامعتبر است');
    }
    final result = rials * factor;
    return Money._(_roundDouble(result, rule));
  }

  /// درصدی از مبلغ — مثلاً مالیات ۱۰٪: `money.percent(10)`.
  /// [percent] ممکن است اعشاری باشد (مثل ۹.۵)؛ درون‌تاب به «نقطه‌اساس»
  /// تبدیل و با حساب BigInt دقیق انجام می‌شود (بدون ممیز شناور).
  Money percent(double percent, {RoundRule rule = RoundRule.nearest}) {
    if (percent.isNaN || percent.isInfinite) {
      throw ArgumentError.value(percent, 'percent', 'درصد نامعتبر است');
    }
    final basisPoints = (percent * 10000).round(); // ۱۰٪ → 100000
    return multiplyByRatio(basisPoints, 1000000, rule: rule);
  }

  /// (این مبلغ × [numerator]) ÷ [denominator] — بدون خطای ممیز شناور.
  /// کاربرد: نرخ‌های کسری، تخصیص هزینه جانبی، مالیات ردیفی.
  /// [denominator] صفر مجاز نیست.
  Money multiplyByRatio(
    int numerator,
    int denominator, {
    RoundRule rule = RoundRule.nearest,
  }) {
    if (denominator == 0) {
      throw ArgumentError.value(denominator, 'denominator', 'مخالف صفر نیست');
    }
    final sign = (rials < 0 != numerator < 0) ? -1 : 1;
    return Money._(
      _divideSigned(
        BigInt.from(rials).abs() * BigInt.from(numerator.abs()),
        BigInt.from(denominator.abs()),
        rule,
        sign: sign,
      ),
    );
  }

  /// تقسیم مساوی به [parts] بخش — مجموع اجزا دقیقاً برابر کل.
  /// باقیمانده (به قدرمطلق کمتر از تعداد بخش‌ها) به بخش‌های اولیه داده
  /// می‌شود. مثال: ۱۰۰ ریال در ۳ بخش → ۳۴+۳۳+۳۳.
  List<Money> split(int parts) {
    if (parts <= 0) {
      throw ArgumentError.value(parts, 'parts', 'تعداد بخش باید مثبت باشد');
    }
    final base = rials ~/ parts; // truncate به سمت صفر
    var remainder = rials - base * parts; // هم‌علامت با کل، |rem|<parts
    final result = <Money>[];
    for (var i = 0; i < parts; i++) {
      var part = base;
      if (remainder > 0) {
        part += 1;
        remainder -= 1;
      } else if (remainder < 0) {
        part -= 1;
        remainder += 1;
      }
      result.add(Money._(part));
    }
    return result;
  }

  /// تخصیص کل به بخش‌ها به‌تناسب وزن‌ها (روش «باقیمانده بزرگ»).
  /// کاربرد: تخصیص تخفیف/هزینه جانبی بین ردیف‌های فاکتور، تقسیم سود.
  /// تضمین: مجموع خروجی دقیقاً برابر [this] است (نه یک ریال کم، نه زیاد).
  /// وزن‌ها باید همگی نامنفی و جمع آن‌ها مثبت باشد؛ وزن صفر → سهم صفر.
  List<Money> allocateByWeight(List<int> weights) {
    if (weights.isEmpty) {
      throw ArgumentError.value(weights, 'weights', 'حداقل یک وزن لازم است');
    }
    if (weights.any((w) => w < 0)) {
      throw ArgumentError.value(weights, 'weights', 'وزن منفی مجاز نیست');
    }
    final totalWeight = weights.fold(0, (a, b) => a + b);
    if (totalWeight <= 0) {
      throw ArgumentError.value(
          weights, 'weights', 'جمع وزن‌ها باید مثبت باشد');
    }

    final total = BigInt.from(rials);
    final wSum = BigInt.from(totalWeight);
    final quotas = <BigInt>[]; // سهم دقیق (جدا نشده)
    final floors = <BigInt>[]; // کسر صحیح هر سهم
    BigInt allocated = BigInt.zero;
    for (final w in weights) {
      final exact = total * BigInt.from(w);
      final floor = exact ~/ wSum;
      quotas.add(exact);
      floors.add(floor);
      allocated += floor;
    }
    // باقیمانده توزیع‌نشده به ترتیب بزرگ‌ترین کسر اعشاری توزیع می‌شود؛
    // در تساوی کسرها، ایندکس کوچک‌تر اولویت دارد (قطعی بودن).
    var remainder = total - allocated;
    final order = List<int>.generate(weights.length, (i) => i)
      ..sort((a, b) {
        final fa = quotas[a] - floors[a] * wSum;
        final fb = quotas[b] - floors[b] * wSum;
        final cmp = fb.compareTo(fa); // نزولی
        return cmp != 0 ? cmp : a - b;
      });
    final results = List<BigInt>.from(floors);
    final step = remainder >= BigInt.zero ? BigInt.one : -BigInt.one;
    for (final i in order) {
      if (remainder == BigInt.zero) break;
      results[i] += step;
      remainder -= step;
    }
    return results.map((v) => Money._(v.toInt())).toList();
  }

  Money abs() => Money._(rials.abs());

  Money max(Money other) => rials >= other.rials ? this : other;
  Money min(Money other) => rials <= other.rials ? this : other;

  // ---------- نمایش ----------

  /// نمایش فارسی با جداکننده سه‌رقمی: «۱٬۲۳۴٬۵۶۷ ریال».
  String formatFa({String currency = 'ریال'}) =>
      '${Digits.toPersian(Digits.groupThousands(rials))} $currency';

  /// نمایش لاتین گروه‌بندی‌شده (گزارش‌ها/چاپ).
  String get formatted => Digits.groupThousands(rials);

  // ---------- مقایسه/برابری ----------

  @override
  int compareTo(Money other) => rials.compareTo(other.rials);

  bool operator >(Money other) => rials > other.rials;
  bool operator <(Money other) => rials < other.rials;
  bool operator >=(Money other) => rials >= other.rials;
  bool operator <=(Money other) => rials <= other.rials;

  @override
  bool operator ==(Object other) => other is Money && other.rials == rials;

  @override
  int get hashCode => rials.hashCode;

  @override
  String toString() => 'Money($rials rial)';

  // ---------- درون‌تاب‌ها ----------

  /// بازگردانی امن BigInt به int64 — خارج از محدوده → خطای فارسی.
  static final BigInt _int64Lo = BigInt.parse('-9223372036854775808');
  static final BigInt _int64Hi = BigInt.parse('9223372036854775807');

  static int _checked(BigInt value) {
    if (value < _int64Lo || value > _int64Hi) {
      throw ArgumentError('مبلغ خارج از محدوده مجاز int64 است: $value');
    }
    return value.toInt();
  }

  static int _roundDouble(double value, RoundRule rule) {
    if (value >= 0) {
      switch (rule) {
        case RoundRule.floor:
          return value.floor();
        case RoundRule.ceil:
          return value.ceil();
        case RoundRule.nearest:
          return (value + 0.5).floor(); // نصف به دور از صفر
      }
    }
    switch (rule) {
      case RoundRule.floor:
        return value.floor();
      case RoundRule.ceil:
        return value.ceil();
      case RoundRule.nearest:
        return (value - 0.5).ceil(); // نصف به دور از صفر
    }
  }

  /// تقسیم قدرمطلق با گرد کردن؛ علامت در پایان اعمال می‌شود تا رفتار
  /// «دور از صفر» در حالت نصف برای اعداد منفی هم یکنواخت بماند.
  static int _divideSigned(
    BigInt numerator,
    BigInt denominator,
    RoundRule rule, {
    int sign = 1,
  }) {
    final absNum = numerator.abs();
    final absDen = denominator.abs();
    final q = absNum ~/ absDen;
    final r = absNum.remainder(absDen);
    var result = q;
    switch (rule) {
      case RoundRule.floor:
        // floor مقدار واقعی: برای منفی‌ها کسرِ گرد به بالا یعنی floor
        result = sign < 0 ? (r > BigInt.zero ? q + BigInt.one : q) : q;
        break;
      case RoundRule.ceil:
        result = sign < 0 ? q : (r > BigInt.zero ? q + BigInt.one : q);
        break;
      case RoundRule.nearest:
        if (r * BigInt.two >= absDen) result = q + BigInt.one;
        break;
    }
    final signed = sign < 0 ? -result : result;
    return _checked(signed);
  }
}
