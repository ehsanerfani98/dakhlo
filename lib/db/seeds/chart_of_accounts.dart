// درخت سرفصل استاندارد حسابداری ایران — Seed اولیه (تسک T12)
// طبق docs/ARCHITECTURE_DESIGN.md §۴.۷ و §۵.۲
//
// قرارداد کدگذاری (رایج در نرم‌افزارهای حسابداری ایران):
//   گروه   = ۲ رقم  (level 1)  فقط جمع‌کننده — postable=false
//   کل     = ۴ رقم  (level 2)  فقط جمع‌کننده — postable=false
//   معین   = ۶ رقم  (level 3)  سطح ثبت سند — postable=true
//   تفصیلی = ۸ رقم  (level 4)  در زمان اجرا به‌ازای هر طرف‌حساب/کالا/حساب
//           بانکی ساخته و با account_relations به معین مربوطه وصل می‌شود؛
//           بنابراین Seed فقط ساختار گروه/کل/معین را ایجاد می‌کند.
//
// محدوده درخت: لازمهٔ موتور ارسال دوطرفه (§۵.۲) — ترازنامه/سود و زیان یک
// فروشگاه و آنلاین‌شاپ. هر سرفصل بعداً از UI قابل غیرفعال‌سازی است و
// افزودن سرفصل سفارشی هم در اختیار کاربر است؛ این لیست «پیش‌فرض» است
// نه محدودیت.
//
// [nature] ماهیت طبیعی حساب: debtor=بدهکار / creditor=بستانکار —
// برای تراز آزمایشی و گزارش‌ها؛ ثبت سند با ماهیت واقعی هر طرف انجام می‌شود.
library;

/// گره درخت سرفصل — بازگشتی؛ فرزندان کدشان با پیشوند والد ساخته می‌شود.
class SeedAccount {
  const SeedAccount(
    this.code,
    this.titleFa,
    this.kind,
    this.nature, {
    this.postable = false,
    this.children = const [],
  });

  final String code;
  final String titleFa;
  final String kind; // group/kol/moein
  final String? nature; // debtor/creditor
  final bool postable;
  final List<SeedAccount> children;

  int get level => switch (kind) {
        'group' => 1,
        'kol' => 2,
        'moein' => 3,
        _ => 4,
      };
}

/// درخت کامل سرفصل پیش‌فرض — ۸ گروه، ۱۸ کل، ۳۱ معین (۵۷ گره).
const List<SeedAccount> seedChartOfAccounts = [
  // ---------- دارایی‌ها ----------
  SeedAccount('11', 'دارایی‌های جاری', 'group', 'debtor', children: [
    SeedAccount('1101', 'موجودی نقد و بانک', 'kol', 'debtor', children: [
      SeedAccount('110101', 'صندوق', 'moein', 'debtor', postable: true),
      SeedAccount('110102', 'بانک‌ها', 'moein', 'debtor', postable: true),
      SeedAccount('110103', 'کارتخوان‌ها', 'moein', 'debtor', postable: true),
    ]),
    SeedAccount('1102', 'حساب‌ها و اسناد دریافتنی', 'kol', 'debtor', children: [
      SeedAccount('110201', 'حساب‌های دریافتنی تجاری (مشتریان)', 'moein',
          'debtor', postable: true),
      SeedAccount('110202', 'اسناد دریافتنی (چک‌های در جریان وصول)', 'moein',
          'debtor', postable: true),
    ]),
    SeedAccount('1103', 'پیش‌پرداخت‌ها', 'kol', 'debtor', children: [
      SeedAccount('110301', 'پیش‌پرداخت به تأمین‌کنندگان', 'moein', 'debtor',
          postable: true),
    ]),
    SeedAccount('1104', 'موجودی کالا و مواد', 'kol', 'debtor', children: [
      SeedAccount('110401', 'موجودی کالا (انبار)', 'moein', 'debtor',
          postable: true),
    ]),
    SeedAccount('1105', 'مالیات و عوارض پرداختی', 'kol', 'debtor', children: [
      SeedAccount('110501', 'اعتبار مالیات بر ارزش افزوده (خرید)', 'moein',
          'debtor', postable: true),
    ]),
  ]),
  SeedAccount('12', 'دارایی‌های غیرجاری', 'group', 'debtor', children: [
    SeedAccount('1201', 'دارایی‌های ثابت مشهود', 'kol', 'debtor', children: [
      SeedAccount('120101', 'اثاثه و تجهیزات فروشگاه و دفتر', 'moein',
          'debtor', postable: true),
    ]),
  ]),

  // ---------- بدهی‌ها ----------
  SeedAccount('21', 'بدهی‌های جاری', 'group', 'creditor', children: [
    SeedAccount('2101', 'حساب‌ها و اسناد پرداختنی', 'kol', 'creditor',
        children: [
      SeedAccount('210101', 'حساب‌های پرداختنی تجاری (تأمین‌کنندگان)', 'moein',
          'creditor', postable: true),
      SeedAccount('210102', 'اسناد پرداختنی (چک‌های پرداختی)', 'moein',
          'creditor', postable: true),
    ]),
    SeedAccount('2103', 'مالیات و عوارض فروش', 'kol', 'creditor', children: [
      SeedAccount('210301', 'مالیات بر ارزش افزوده فروش (پرداختنی)', 'moein',
          'creditor', postable: true),
    ]),
    SeedAccount('2104', 'پیش‌دریافت‌ها', 'kol', 'creditor', children: [
      SeedAccount('210401', 'پیش‌دریافت از مشتریان', 'moein', 'creditor',
          postable: true),
    ]),
  ]),

  // ---------- حقوق مالکانه ----------
  SeedAccount('31', 'حقوق مالکانه', 'group', 'creditor', children: [
    SeedAccount('3101', 'سرمایه', 'kol', 'creditor', children: [
      SeedAccount('310101', 'سرمایه (آورده مالک)', 'moein', 'creditor',
          postable: true),
    ]),
    SeedAccount('3102', 'سود (زیان) انباشته', 'kol', 'creditor', children: [
      SeedAccount('310201', 'سود (زیان) انباشته', 'moein', 'creditor',
          postable: true),
    ]),
  ]),

  // ---------- درآمدها ----------
  SeedAccount('41', 'درآمدهای عملیاتی', 'group', 'creditor', children: [
    SeedAccount('4101', 'فروش', 'kol', 'creditor', children: [
      SeedAccount('410101', 'فروش کالا', 'moein', 'creditor', postable: true),
      SeedAccount('410102', 'فروش خدمات', 'moein', 'creditor', postable: true),
      SeedAccount('410103', 'فروش اینترنتی (آنلاین‌شاپ)', 'moein', 'creditor',
          postable: true),
    ]),
    SeedAccount('4102', 'سایر درآمدهای عملیاتی', 'kol', 'creditor', children: [
      SeedAccount('410201', 'اضافه (سود) موجودی انبار', 'moein', 'creditor',
          postable: true),
    ]),
  ]),
  SeedAccount('42', 'برگشت از فروش و تخفیفات', 'group', 'debtor', children: [
    SeedAccount('4201', 'برگشت از فروش', 'kol', 'debtor', children: [
      SeedAccount('420101', 'برگشت از فروش کالا', 'moein', 'debtor',
          postable: true),
    ]),
  ]),

  // ---------- بهای تمام‌شده ----------
  SeedAccount('51', 'بهای تمام‌شده کالای فروش‌رفته', 'group', 'debtor',
      children: [
    SeedAccount('5101', 'بهای تمام‌شده کالای فروش‌رفته', 'kol', 'debtor',
        children: [
      SeedAccount('510101', 'بهای تمام‌شده کالای فروش‌رفته', 'moein', 'debtor',
          postable: true),
    ]),
  ]),

  // ---------- هزینه‌ها ----------
  SeedAccount('61', 'هزینه‌های عملیاتی', 'group', 'debtor', children: [
    SeedAccount('6101', 'هزینه‌های توزیع و فروش', 'kol', 'debtor', children: [
      SeedAccount('610101', 'هزینه حمل و ارسال سفارش‌ها', 'moein', 'debtor',
          postable: true),
      SeedAccount('610102', 'هزینه تبلیغات و بازاریابی', 'moein', 'debtor',
          postable: true),
      SeedAccount('610103', 'کارمزد پلتفرم‌های فروش آنلاین', 'moein', 'debtor',
          postable: true),
    ]),
    SeedAccount('6102', 'هزینه‌های عمومی و اداری', 'kol', 'debtor', children: [
      SeedAccount('610201', 'حقوق و دستمزد کارکنان', 'moein', 'debtor',
          postable: true),
      SeedAccount('610202', 'اجاره محل کسب', 'moein', 'debtor',
          postable: true),
      SeedAccount('610203', 'آب، برق، گاز و مخابرات', 'moein', 'debtor',
          postable: true),
      SeedAccount('610204', 'ملزومات و لوازم مصرفی', 'moein', 'debtor',
          postable: true),
      SeedAccount('610205', 'کارمزد و هزینه‌های بانکی', 'moein', 'debtor',
          postable: true),
      SeedAccount('610206', 'سایر هزینه‌های عمومی و اداری', 'moein', 'debtor',
          postable: true),
    ]),
    SeedAccount('6103', 'کسری و زیان موجودی', 'kol', 'debtor', children: [
      SeedAccount('610301', 'کسری و زیان موجودی انبار', 'moein', 'debtor',
          postable: true),
    ]),
  ]),
];

/// شمارش کل گره‌های درخت (برای تست و گزارش Seed).
int countSeedAccounts([List<SeedAccount>? nodes]) {
  nodes ??= seedChartOfAccounts;
  return nodes.fold(0, (sum, n) => sum + 1 + countSeedAccounts(n.children));
}
