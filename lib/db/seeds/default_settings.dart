// تنظیمات پیش‌فرض «حسابینو» — Seed اولیه (تسک T12)
// طبق docs/ARCHITECTURE_DESIGN.md §۴.۱ و §۸
//
// نیازنامه ۲۰ گروه تنظیم خواسته است؛ این فایل «هسته ضروری» همان گروه‌ها را
// با مقدار پیش‌فرض و توضیح فارسی هر آیتم می‌سازد تا موتورها (اسناد، انبار،
// ارسال، مالیات) از روز اول به تنظیمات وصل باشند. گروه‌های صرفاً UI
// (ظاهر/داشبورد/پرینت و ...) در فاز تنظیمات (T40/T41) به همین جدول اضافه
// می‌شوند؛ ساختار گروهی از همین الگو پیروی می‌کند.
//
// قواعد:
// * هر آیتم group+key یکتاست (UNIQUE در جدول settings).
// * valueTyped: str/int/bool — مقدار در ستون هم‌نوع ذخیره می‌شود.
// * هیچ آیتمی مقدار «دمو» ندارد؛ مقادیر خالی یعنی کاربر باید تکمیل کند.
library;

/// یک ردیف تنظیم پیش‌فرض.
class SeedSetting {
  const SeedSetting(
    this.group,
    this.key,
    this.valueTyped,
    this.titleFa,
    this.descriptionFa, {
    this.str,
    this.int,
    this.bool,
  });

  final String group;
  final String key;
  final String valueTyped;
  final String titleFa;
  final String descriptionFa;
  final String? str;
  final int? int;
  final bool? bool;

  Map<String, Object?> toRow() => {
        'group': group,
        'key': key,
        'value_typed': valueTyped,
        'value_str': str,
        'value_int': int,
        'value_bool': bool,
        'title_fa': titleFa,
        'description_fa': descriptionFa,
        'is_visible': true,
      };
}

/// تنظیمات پیش‌فرض — ۲۷ آیتم در ۱۴ گروه.
const List<SeedSetting> seedSettings = [
  // ---- مشخصات کسب‌وکار (store) ----
  SeedSetting('store', 'name', 'str', 'نام فروشگاه',
      'در سربرگ فاکتورها، چاپ و گزارش‌ها نمایش داده می‌شود.', str: ''),
  SeedSetting('store', 'phone', 'str', 'تلفن فروشگاه',
      'شماره تماس برای نمایش در فاکتور و پیش‌فاکتور.', str: ''),
  SeedSetting('store', 'address', 'str', 'نشانی فروشگاه',
      'برای نمایش در فاکتور و ارسال سفارش‌های آنلاین.', str: ''),
  SeedSetting('store', 'economic_code', 'str', 'کد اقتصادی و شناسه ملی',
      'برای فاکتور رسمی و سامانه مؤدیان؛ بعداً تکمیل کنید.', str: ''),
  SeedSetting('store', 'business_type', 'str', 'نوع کسب‌وکار (پروفایل صنعت)',
      'general=عمومی، clothing=پوشاک، spare_parts=لوازم یدکی، '
      'online_shop=آنلاین‌شاپ؛ ماژول‌های مرتبط را فعال می‌کند.',
      str: 'general'),

  // ---- فروش (sale) ----
  SeedSetting('sale', 'default_tax_enabled', 'bool',
      'محاسبه مالیات بر ارزش افزوده در فروش',
      'پیش‌فرض روشن؛ نرخ از «مالیات» گرفته می‌شود و قابل تغییر است.',
      bool: true),
  SeedSetting('sale', 'default_payment_kind', 'str', 'نوع پرداخت پیش‌فرض فروش',
      'cash=نقد، credit=نسیه، installment=اقساطی، mixed=ترکیبی؛ '
      'در فرم فروش به‌عنوان انتخاب اولیه گذاشته می‌شود.',
      str: 'cash'),
  SeedSetting('sale', 'auto_post_on_confirm', 'bool',
      'ارسال خودکار به حسابداری هنگام قطعی‌سازی فروش',
      'اگر خاموش شود، سند حسابداری باید دستی از ماژول حسابداری صادر شود.',
      bool: true),

  // ---- خرید (purchase) ----
  SeedSetting('purchase', 'auto_post_on_confirm', 'bool',
      'ارسال خودکار به حسابداری هنگام قطعی‌سازی خرید',
      'مانند فروش؛ برای کنترل کامل دستی خاموش کنید.', bool: true),
  SeedSetting('purchase', 'update_prices_from_invoice', 'bool',
      'به‌روزرسانی قیمت خرید کالا از فاکتور',
      'پس از قطعی‌سازی فاکتور خرید، آخرین قیمت خرید کالا ذخیره می‌شود.',
      bool: true),

  // ---- انبار (warehouse) ----
  SeedSetting('warehouse', 'allow_negative_stock', 'bool',
      'اجازه فروش بدون موجودی (موجودی منفی)',
      'پیش‌فرض: ممنوع با پیام خطای واضح. اگر فعال شود، هر فروش بدون موجودی '
      'با هشدار در تاریخچه عملیات (Audit) ثبت می‌شود.',
      bool: false),
  SeedSetting('warehouse', 'default_valuation_method', 'str',
      'روش ارزش‌گذاری پیش‌فرض کالای جدید',
      'wa=میانگین موزون (پیش‌فرض)، fifo=فایفو با لایه‌های بهایی؛ '
      'برای هر کالا قابل تغییر است.',
      str: 'wa'),

  // ---- حسابداری (accounting) ----
  SeedSetting('accounting', 'rounding_rule', 'str', 'قاعده گرد کردن مبالغ',
      'half_up=رند نرمال (۰٫۵ به بالا)، down=کسر، up=اضافه؛ '
      'برای تقسیم تخفیف و هزینه روی ردیف‌ها.', str: 'half_up'),

  // ---- خزانه‌داری (treasury) ----
  SeedSetting('treasury', 'default_payment_method', 'str',
      'روش پرداخت پیش‌فرض دریافت/پرداخت',
      'cash=نقد، card_transfer=کارت به کارت، pos=کارتخوان، check=چک.',
      str: 'cash'),

  // ---- چک (checks) ----
  SeedSetting('checks', 'due_reminder_days', 'int',
      'هشدار سررسید چک (روز)', 'چند روز پیش از سررسید، چک در فهرست هشدار می‌آید.',
      int: 3),

  // ---- مالیات (tax) ----
  SeedSetting('tax', 'calculate_on_line', 'bool',
      'محاسبه مالیات در سطح ردیف فاکتور',
      'روشن: مالیات هر ردیف جدا حساب و جمع می‌شود (دقیق‌تر برای گرد کردن).',
      bool: true),

  // ---- فروش آنلاین (online) ----
  SeedSetting('online', 'enabled', 'bool', 'فعال‌سازی ماژول فروش آنلاین',
      'برای آنلاین‌شاپ روشن کنید؛ وضعیت سفارش و کد رهگیری پستی اضافه می‌شود.',
      bool: false),
  SeedSetting('online', 'default_courier', 'str', 'سرویس ارسال پیش‌فرض',
      'مثلاً «پست پیشتاز» یا «تیپاکس»؛ در سفارش‌های آنلاین پیش‌فرض است.',
      str: ''),

  // ---- طرف‌حساب‌ها (parties) ----
  SeedSetting('parties', 'credit_limit_enabled', 'bool',
      'کنترل سقف اعتبار مشتری',
      'اگر روشن شود، فروش نسیه از سقف اعتبار مشتری عبور نمی‌کند.',
      bool: false),

  // ---- کالا (products) ----
  SeedSetting('products', 'track_serial_default', 'bool',
      'پیگیری سریال‌ساخت برای کالای جدید',
      'پیش‌فرض خاموش؛ برای کالاهای سریال‌دار (موبایل و ...) در خود کالا فعال کنید.',
      bool: false),
  SeedSetting('products', 'track_batch_default', 'bool',
      'پیگیری بچ و انقضا برای کالای جدید',
      'پیش‌فرض خاموش؛ برای کالاهای تاریخی‌دار در خود کالا فعال کنید.',
      bool: false),

  // ---- امنیت (security) ----
  SeedSetting('security', 'admin_must_change_password', 'bool',
      'تغییر رمز مدیر در اولین ورود',
      'کاربر مدیر با رمز اولیه ساخته شده؛ تا تغییر ندهد این هشدار برقرار است.',
      bool: true),
  SeedSetting('security', 'audit_log_enabled', 'bool',
      'ثبت تاریخچه عملیات حساس',
      'ایجاد/اصلاح/حذف/قطعی‌سازی و ورود کاربران در audit_log ثبت می‌شود.',
      bool: true),

  // ---- پشتیبان‌گیری (backup) ----
  SeedSetting('backup', 'auto_backup_enabled', 'bool',
      'پشتیبان‌گیری خودکار',
      'پیش‌فرض روشن؛ اجرای واقعی خودکار در فاز پشتیبان‌گیری فعال می‌شود.',
      bool: true),
  SeedSetting('backup', 'max_backups', 'int', 'حداکثر تعداد نسخه پشتیبان',
      'نسخه‌های قدیمی‌تر خودکار حذف می‌شوند.', int: 5),

  // ---- عمومی (general) ----
  SeedSetting('general', 'currency_display', 'str', 'واحد نمایش مبالغ',
      'toman=تومان یا rial=ریال؛ ذخیره‌سازی دیتابیس همیشه ریال صحیح است.',
      str: 'toman'),
  SeedSetting('general', 'date_calendar', 'str', 'تقویم سیستم',
      'برنامه فقط شمسی است؛ این تنظیم برای فرمت نمایش تاریخ در گزارش‌هاست.',
      str: 'jalali'),
];
