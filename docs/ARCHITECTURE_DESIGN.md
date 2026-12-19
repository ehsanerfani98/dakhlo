# طراحی معماری، مدل داده و نقشه مهاجرت — «حسابینو» نسخه Production

> **سند:** فاز ۲ برنامه ۹ فازی — مبنای فنی همه مراحل کدنویسی
> **تاریخ:** ۱۴۰۵/۰۹/۲۸ شمسی (۲۰۲۶-۱۲-۱۹) | **وضعیت:** مصوب (تأیید کارفرما)
> **مکمل:** `docs/ANALYSIS_REPORT.md` (تحلیل وضعیت موجود) و `TASKS.md` (برنامه اجرایی)
> **قاعده حاکم:** این سند قرارداد فنی پروژه است؛ هر تسک کدنویسی باید مطابق آن اجرا شود و هر انحراف باید ابتدا در همین سند مستند و به‌روزرسانی شود.

---

## ۱. اصول طراحی (استخراج از نیازنامه)

1. **صحت مالی مطلق:** هیچ عددی در سیستم بدون سند و بدون رد پای حسابداری تغییر نمی‌کند. هر تغییر پولی/موجودی داخل یک تراکنش اتمی و با ارسال دوطرفه متوازن انجام می‌شود.
2. **تاریخ شمسی همه‌جا:** تمام ورودی، نمایش و گزارش‌ها شمسی؛ ذخیره‌سازی دوگانه (میلادی برای محاسبه/فیلتر، شمسی برای نمایش).
3. **پول:** مبنا **ریال صحیح (INTEGER)** در دیتابیس؛ نمایش تومان/ریال فقط در لایه UI.
4. **اصطلاح‌شناسی فارسی:** همه برچسب‌ها با واژگان رایج حسابداری و انبارداری ایران (فاکتور، رسید، حواله، کاردکس، سرفصل، معین، تفصیلی...).
5. **زنجیره اسناد:** هر سند می‌تواند به سند مبنا ارجاع داشته باشد و هیچ سند قطعی حذف/ویرایش مستقیم نمی‌شود؛ اصلاح فقط با سند اصلاحی/برگشتی.
6. **مقیاس‌پذیری:** طراحی برای ده‌ها هزار سند در چند سال مالی با پاجینیشن و Query ایندکس‌شده.
7. **سادگی تجربه کاربر:** ثبت یک فروش ساده باید بدون دیدن ده‌ها فیلد ممکن باشد (فرم تدریجی + پیش‌فرض‌های هوشمند).
8. **قابلیت اطمینان با تست:** هر قاعده مالی/انباری باید حداقل یک تست واحد و یک تست سناریو داشته باشد؛ بدون تست، تسک کامل نیست.
9. **پرهیز از هاردکد قوانین ایرانی:** نرخ مالیات، سرفصل‌ها، فرم‌ها و قواعد ارسال در دیتابیس/تنظیمات قرار می‌گیرند؛ موارد نیازمند مستند رسمی (مؤدیان، صیادی، نرخ جاری VAT) فقط با استناد به منبع رسمی پیاده می‌شوند و در غیر این صورت به‌صورت قابل تنظیم با هشدار مستند می‌مانند.
10. **حفظ دارایی کاربران فعلی:** داده‌های نسخه ۲ با مهاجرت اتمی و Snapshot ایمنی به نسخه ۳ منتقل می‌شوند؛ هیچ جدول قدیمی حذف فوری نمی‌شود.

---

## ۲. پشته فناوری نهایی

| حوزه | انتخاب | دلیل |
|---|---|---|
| فریم‌ورک | Flutter 3.35.7 (قفل مثل CI فعلی) | پایداری CI تثبیت‌شده؛ ارتقا فقط در فاز ۹ و با تست کامل |
| State | `provider` + معماری Service-Repository (بدون معرفی BLoC) | هم‌خوان با کد فعلی؛ کاهش ریسک؛ Providerهای مجزا به‌ازای هر ماژول |
| دیتابیس | **Drift** (روی SQLite/sqflite) با `build_runner` | تایپ‌سیفتی، Migration رسمی، Query و Stream تایپ‌شده، تست روی SQLite واقعی، پشتیبانی از Raw SQL برای گزارش‌های پیچیده |
| تاریخ شمسی | `shamsi_date` (موجود) + تبدیل محوری در `core/date` | پکیج تثبیت‌شده و تست‌شده در پروژه |
| PDF/چاپ | `pdf` + `printing` | تولید فاکتور رسمی و برچسب بارکد فارسی (فونت Vazirmatn embedding) |
| Excel | `excel` | خروجی گزارش‌ها |
| مالیات/مؤدیان | ماژول داخلی + HTTP client سبک (`dio`) | ارسال به سرویس مؤدیان به‌عنوان سرویس خارجی قابل پیکربندی |
| رمزنگاری پشتیبان | `encrypt` (AES) | پشتیبان رمزدار با کلید مبتنی بر تنظیم کاربر |
| تست | `flutter_test` + `drift` native test DB | تست domain بدون نیاز به دستگاه |

**قاعده وابستگی (اجباری):** `ui → services → domain → db/core`؛ دامنه (domain) هرگز Flutter یا UI را import نمی‌کند؛ UI هرگز مستقیم SQL نمی‌زند.

---

## ۳. لایه‌بندی و ساختار پوشه‌ها

```
lib/
├── core/                     # ابزار پایه (بدون منطق کسب‌وکار)
│   ├── theme/                # تم فعلی + تم تبلت/دسکتاپ
│   ├── date/                 # JalaliUtils گسترش‌یافته + DateRange شمسی + DualDate
│   ├── money/                # Money(ریال صحیح) + تبدیل تومان/ریال + RoundRule
│   ├── result/               # Result<T>، AppError با پیام فارسی، Validation
│   └── constants/            # ثابت‌های دامنه (نوع سند، وضعیت، روش پرداخت)
├── db/
│   ├── tables/               # تعریف جدول‌های Drift به تفکیک حوزه
│   ├── app_db.dart           # Database class + Migration v3
│   ├── seeds/                # سرفصل استاندارد + تنظیمات پیش‌فرض + انبار/صندوق اولیه
│   └── migrations/           # اسکریپت‌های v2→v3 (تبدیل داده‌های فعلی)
├── domain/
│   ├── accounting/           # موتور سند دوطرفه، توازن، قواعد ارسال (خالص)
│   ├── inventory/            # کاردکس، ارزش‌گذاری WA/FIFO، کنترل موجودی (خالص)
│   ├── documents/            # قواعد چرخه سند: draft→confirm→return/cancel، شماره‌گذاری
│   └── treasury/             # قواعد دریافت/پرداخت/چک
├── repositories/             # DAOهای Drift (تنها مسیر داده)
├── services/                 # ارکستراسیون: DocumentService، PostingService، SettingsService،
│                             # BackupService، AuditService، AuthService، ReportService، ExportService
├── features/                 # UI ماژول‌وار (هر پوشه: screens + widgets + local providers)
│   ├── dashboard/ products/ sales/ purchases/ warehouse/ parties/
│   ├── treasury/ checks/ accounting/ tax/ reports/ settings/
└── shared/                   # ویجت مشترک: MoneyField، JalaliField، StatusChip، DocListTable،
                              # EmptyState، ConfirmDialog حساس، SearchBox سراسری
```

**State per feature:** هر ماژول یک Provider مجزا که فقط به Service وصل است؛ Provider خدای فعلی (`ShopProvider`) در فاز ۳–۴ تکه‌تکه به ماژول‌ها منتقل و در انتها حذف می‌شود (بدون حذف قابلیت).

---

## ۴. مدل داده — Schema نسخه ۳

قواعد عمومی: همه جدول‌ها `id INTEGER PK AUTOINCREMENT`، `created_at`/`updated_at` epoch؛ همه FK با `FOREIGN KEY (...) REFERENCES ... ON DELETE RESTRICT`؛ همه مبالغ `INTEGER` ریال؛ حذف فیزیکی فقط از مسیر سرویس و برای Draft.

### ۴.۱ هسته و زیرساخت

| جدول | ستون‌های کلیدی | نقش |
|---|---|---|
| `app_meta` | key PK, value | نسخه Schema، فلگ مهاجرت واحد پول (تومان→ریال)، آخرین پشتیبان |
| `settings` | group, key, value_typed, value_str/int/bool, title_fa, description_fa, is_visible, updated_by | تنظیمات ۲۰ گروهی نیازنامه با توضیح فارسی هر آیتم |
| `users` | username, display_name, password_hash, is_active, last_login | کاربران؛ رمز با hash (نمک‌دار) |
| `roles` | name_fa, permissions (JSON) | RBAC؛ نقش‌های پیش‌فرض: مدیر، حسابدار، انباردار، فروشنده |
| `user_roles` | user_id, role_id | n:n |
| `audit_log` | user_id, action, entity, entity_id, before_json, after_json, at | تاریخچه همه عملیات حساس (ایجاد/اصلاح/حذف/قطعی‌سازی/ورود) |
| `fiscal_years` | title_fa, start_g, end_g, start_j, end_j, status(open/closed), closing_voucher_id | سال مالی؛ فقط یک سال باز هم‌زمان |
| `number_sequences` | scope (doc_type/voucher/fiscal), prefix, next_no, padding | شماره‌گذاری ترتیبی و یکتا (جایگزین millis) |

### ۴.۲ طرف حساب‌ها (Parties)

| جدول | ستون‌های کلیدی | نقش |
|---|---|---|
| `parties` | kind(customer/supplier/both), code, full_name, phone, phone2, address, city, national_id/economic_code, credit_limit, credit_enabled, note, is_active | جایگزین customers فعلی + تأمین‌کننده واقعی |
| `party_contacts` | party_id, kind, value | تماس‌های چندگانه |

مانده هر طرف حساب **هرگز فیلد ذخیره‌شده نیست**؛ همیشه از دفاتر حسابداری/پرداخت‌ها محاسبه می‌شود (View + Query شمارنده).

### ۴.۳ کالا و خدمات

| جدول | ستون‌های کلیدی | نقش |
|---|---|---|
| `categories` | parent_id, name_fa, path | دسته درختی (جایگزین رشته آزاد فعلی) |
| `products` | kind(goods/service), code, name_fa, category_id, base_unit_id, is_active, track_serial, track_batch, image_json, reorder_point, reorder_qty, default_sell_price, default_buy_price, valuation_method(wa/fifo)، + فیلدهای صنعت اختیاری (brand, tech_code, car_models_json, season, material) | موجودیت کالا/خدمت |
| `product_units` | product_id, name_fa, factor_to_base, is_default, barcode | واحد ثانویه (کارتن=۱۲ و ...) |
| `product_barcodes` | product_id, barcode UNIQUE, unit_id | چند بارکد به‌ازای کالا/واحد |
| `product_prices` | product_id, kind(buy/sell), unit_id, price, from_g, from_j, source_doc_id | تاریخچه قیمت با مبنای سند |
| `variants` | product_id, sku UNIQUE, barcode, attributes_json(سایز/رنگ)، is_active | تنوع (مثلاً مشکی-L) به‌صورت موجودیت مستقل با موجودی خودش |
| `serials` | variant_id/product_id, serial, status(in_stock/sold/returned), doc_line_id | سری‌ساخت/IMEI |
| `batches` | product_id, batch_no, expiry_g, expiry_j, qty | بچ و انقضا |

**موجودی در جدول کالا نیست** — فقط در `stock_levels` و منبع حقیقت آن `stock_moves` است.

### ۴.۴ انبار

| جدول | ستون‌های کلیدی | نقش |
|---|---|---|
| `warehouses` | name_fa, kind(main/branch/return), address, is_active | انبار چندگانه |
| `warehouse_locations` | warehouse_id, code, name_fa | جایگاه (قفسه/ردیف) |
| `stock_moves` | **کاردکس**: doc_id, doc_line_id, move_kind(in/out/transfer_in/transfer_out/adjust), product_id, variant_id, unit_id, qty_base, unit_cost, warehouse_id, target_warehouse_id, batch_id, serial_json, date_g, date_j, move_no | منبع حقیقت موجودی؛ فقط درج، هرگز تغییر/حذف |
| `stock_levels` | product_id, variant_id, warehouse_id, qty_base, avg_cost, updated_at | تجمیع قابل بازسازی از کاردکس (`rebuildStockLevels`) |
| `cost_layers` | product_id, variant_id, warehouse_id, qty, unit_cost, doc_id, date | لایه‌های بهایی برای FIFO |
| `stocktakes` | warehouse_id, date, status(draft/confirmed), keeper, note | جلسه انبارگردانی |
| `stocktake_lines` | stocktake_id, product_id, variant_id, counted_qty, system_qty, diff_qty | شمارش + مغایرت |

### ۴.۵ اسناد تجاری (ستون فقرات سیستم)

| جدول | ستون‌های کلیدی | نقش |
|---|---|---|
| `documents` | doc_type (sales_invoice/purchase_invoice/pre_invoice_sales/pre_invoice_purchase/order_sales/order_purchase/sales_return/purchase_return/opening_stock/adjustment_in/out/transfer), **doc_no ترتیبی یکتا به‌ازای سال مالی**, fiscal_year_id, status(draft/confirmed/returned/canceled), party_id, party_name_snapshot, date_g, date_j, subtotal, line_discount, invoice_discount, freight, other_cost, tax_amount, tax_rate_used, total, paid_total, cash_total, credit_total, payment_kind(cash/credit/installment/mixed), warehouse_id, target_warehouse_id, ref_doc_id (زنجیره), shipping_status, tracking_code, note, posted_voucher_id, created_by, confirmed_at | هدر همه اسناد |
| `doc_lines` | doc_id, line_no, product_id, variant_id, product_name_snapshot, unit_id, unit_factor, qty_base, qty_unit, unit_price, line_discount, tax_rate, tax_amount, line_total, unit_cost_source, note | ردیف‌های همه اسناد |
| `doc_charges` | doc_id, kind(freight/other), title, amount, allocation_rule(by_value/by_qty/none) | هزینه‌های جانبی سند و نحوه تخصیص به بهای تمام‌شده |
| `doc_payments` | doc_id, payment_id, amount | تخصیص پرداخت‌ها به سند (چند پرداخت روی یک سند و بالعکس) |
| `installments` | doc_id, seq, due_date_g/j, amount, status, paid_payment_id | اقساط فروش |
| `online_orders` | doc_id, channel, status(pending/processing/packed/shipped/delivered/returned), tracking_code, courier | پروفایل آنلاین‌شاپ |

### ۴.۶ خزانه‌داری

| جدول | ستون‌های کلیدی | نقش |
|---|---|---|
| `cash_accounts` | name_fa, kind(cash/bank/pos), bank_name, account_no, iban, pos_serial, opening_balance, is_active | صندوق/بانک/کارتخوان چندگانه |
| `payments` | kind(receipt/payment/transfer), party_id, cash_account_id, target_cash_account_id, method(cash/card_transfer/pos/check/other), amount, date_g/j, ref_doc_id, note, status, number_seq | دریافت/پرداخت/انتقال مستقل + تسویه چندفاکتوری با doc_payments |
| `checks` | direction(received/issued), party_id, cash_account_id, sayadi_id (۱۶ رقم، اعتبارسنجی طول/رقم), check_no, bank_name, branch, due_date_g/j, amount, status(in_hand/deposited/endorsed/transferred/cashed/bounced/canceled/returned_to_issuer), holder_party_id, linked_doc_id, linked_payment_id, bounce_reason | ماژول چک کامل مطابق صیادی |

### ۴.۷ حسابداری

| جدول | ستون‌های کلیدی | نقش |
|---|---|---|
| `accounts` | code (سلسله‌مراتبی), title_fa, kind(group/kol/moein/tafsili/tafsili_shanavar), parent_id, level, nature(debtor/creditor), is_postable, is_active, group_code, kol_code | درخت سرفصل مطابق استاندارد ایران؛ تفصیلی شناور با نوع شناور جدا |
| `account_relations` | account_id, tafsili_id, kind | اتصال تفصیلی‌ها (طرف حساب‌ها/کالاها به سرفصل‌ها) |
| `journal_entries` | voucher_no (ترتیبی به‌ازای سال), fiscal_year_id, date_g/j, kind(manual/auto_opening/auto_doc/auto_adjust/auto_closing), doc_id, description_fa, status(draft/temporary/final), is_balanced, total_debit, total_credit, created_by, posted_at | سربرگ سند حسابداری |
| `journal_lines` | entry_id, line_no, account_id, kol_id, moein_id, tafsili_id, tafsili_shanavar_id, description, debit, credit | ردیف سند؛ **CHECK(debit=0 OR credit=0)**؛ توازن در سطح سند در سرویس اجباری |
| `posting_rules` | event (sale_cash/sale_credit/cogs/purchase/purchase_return/sales_return/payment_receipt/payment_issued/check_bounced/expense/...), debit_account, credit_account, tafsili_source, priority, is_active | قواعد ارسال قابل تنظیم؛ سرویس ارسال بر اساس آن‌ها سند می‌سازد |

**Invariantهای حسابداری (اجباری در سرویس + تست):**
1. `SUM(debit) = SUM(credit)` برای هر `journal_entries` — عدم توازن = رد ثبت.
2. هر سند تجاری قطعی دقیقاً یک voucher مرتبط دارد (`posted_voucher_id`)؛ حذف سند تجاری ممنوع، فقط برگشتی که voucher مخالف می‌سازد.
3. سرفصل postable فقط در سطح معین/تفصیلی؛ گروه/کل فقط جمع‌کننده.
4. سال مالی بسته → هیچ ثبت جدید در آن سال.

### ۴.۸ مالیات و مؤدیان

| جدول | ستون‌های کلیدی | نقش |
|---|---|---|
| `tax_rates` | name_fa, rate_percent, kind(vat/other), from_date, is_default, note | نرخ قابل تنظیم (پیش‌فرض مطابق قانون جاری؛ در UI هشدار «مطابق آخرین مصوبه به‌روزرسانی شود») |
| `moadian_invoices` | doc_id, subject_type, send_status(not_sent/queued/sent/failed/canceled), moadian_uid, reference_number, error_message, attempts, sent_at | صف ارسال و وضعیت پیگیری مؤدیان (پیاده‌سازی فقط بر اساس مستندات رسمی سامانه؛ بدون آن، ساختار آماده می‌ماند) |

### ۴.۹ گزارش‌ها

گزارش‌ها Query تایپ‌شده Drift + Raw SQL روی Viewها (`v_journal_ledger`, `v_stock_kardex`, `v_party_balance`, `v_doc_chain`)؛ هیچ گزارشی روی آرایه‌های حافظه ساخته نمی‌شود. خروجی Excel/PDF در لایه Service.

---

## ۵. موتور حسابداری — منطق عملیاتی

### ۵.۱ چرخه ارسال سند به حسابداری (PostingService)

```
ثبت سند (draft) → تأیید سند (confirm):
  داخل یک تراکنش واحد:
    ۱) اعتبارسنجی قواعد دامنه (موجودی، سقف مرجوعی، سقف اعتبار، سال باز)
    ۲) درج doc_lines نهایی + کاردکس (stock_moves) + بهای تمام‌شده (WA/FIFO)
    ۳) تولید voucher متوازن از posting_rules (فروش/COGS/موجودی/دریافتنی/...)
    ۴) درج doc_payments + payments (در صورت پرداخت)
    ۵) به‌روزرسانی number_sequences و status=confirmed
```

### ۵.۲ نگاشت رویداد → حساب (پیش‌فرض Seed، قابل تنظیم)

| رویداد | بدهکار | بستانکار |
|---|---|---|
| فروش نقدی | صندوق/بانک | فروش کالا |
| فروش نسیه | دریافتنی از مشتریان | فروش کالا |
| بهای تمام‌شده فروش | بهای تمام‌شده فروش کالاشده | موجودی کالا |
| خرید کالا | موجودی کالا | پرداختنی به تأمین‌کنندگان / صندوق |
| برگشت از فروش | برگشت از فروش | دریافتنی/صندوق |
| برگشت از خرید | پرداختنی/صندوق | برگشت از خرید |
| دریافت از مشتری | صندوق/بانک | دریافتنی از مشتریان |
| پرداخت به تأمین‌کننده | پرداختنی به تأمین‌کنندگان | صندوق/بانک |
| هزینه | هزینه مربوطه | صندوق/بانک |
| چک برگشتی | دریافتنی از مشتریان | اسناد دریافتنی (چک) |

*(نقشه‌های فوق با کدهای درخت سرفصل استاندارد در `seeds/chart_of_accounts.dart` پیاده می‌شود؛ تفصیلی‌ها: مشتری، تأمین‌کننده، کالا، بانک و ... از طریق `account_relations`.)*

### ۵.۳ ارزش‌گذاری موجودی

- **میانگین موزون (پیش‌فرض):** همان فرمول تست‌شده فعلی `CostUtils` — حفظ و انتقال به `domain/inventory/valuation.dart` با تست کامل.
- **FIFO:** با `cost_layers`؛ در فروش، بهای تمام‌شده = مصرف لایه‌ها از قدیمی به جدید؛ هر دو روش در تنظیمات به‌ازای کالا قابل انتخاب.
- در تغییر روش ارزش‌گذاری، سند تعدیل بهایی الزامی است (قاعده دامنه).

---

## ۶. موتور انبار — منطق عملیاتی

1. **تک منبع حقیقت:** `stock_moves` فقط-append؛ `stock_levels` کش محاسباتی است و با `rebuildStockLevels(product)` از کاردکس بازسازی می‌شود (ابزار خودترمیمی).
2. **موجودی منفی:** پیش‌فرض ممنوع (خطای فارسی واضح)؛ در تنظیمات به‌ازای فروشگاه قابل اجازه با ثبت هشدار در Audit.
3. **انبار چندگانه:** هر سند انبار مربوطه و انبار مقصد (انتقال) را مشخص می‌کند؛ انتقال = دو حرکت متوازن در همان تراکنش.
4. **کنترل‌های تراکنش:** ثبت فاکتور فروش، خرید، برگشت، تعدیل، انتقال و انبارگردانی — همگی در یک `transaction` که کاردکس + حسابداری + سطح موجودی را یکجا تغییر می‌دهد.
5. **انبارگردانی:** جلسه شمارش → تایید مغایرت → تولید سند تعدیل (in/out) با voucher «تعدیل موجودی»؛ سود/زیان انبار در حساب مربوطه ثبت می‌شود.

---

## ۷. چرخه سند و زنجیره ارجاع

```
draft ──confirm──▶ confirmed ──return──▶ returned (سند برگشتی مرتبط)
   │                    │
   │ cancel             │ (اصلاح مبلغ/جمع: فقط با سند اصلاحی/تعدیل)
   ▼                    ▼
canceled             دست‌نخورده می‌ماند
```

- حذف فیزیکی فقط برای draft؛ اسناد confirmed فقط با سند مقابل خنثی می‌شوند.
- `ref_doc_id` زنجیره می‌سازد: پیش‌فاکتور → سفارش → فاکتور → برگشت؛ گزارش زنجیره هر سند از همین ستون بازسازی می‌شود.
- هر تغییر حساس در `audit_log` ثبت می‌شود (چه کسی، کی، چه چیزی، قبل/بعد).

---

## ۸. تنظیمات، RBAC و امنیت

- **۲۰ گروه تنظیم نیازنامه** در `settings` با `title_fa`/`description_fa` برای هر آیتم؛ UI تنظیمات فقط گروه‌های مرتبط با کسب‌وکار فعال را نشان می‌دهد (قاعده نیازنامه).
- **RBAC:** مجوزها را دانه‌ای (module + action: view/create/confirm/delete/export) در `roles.permissions` (JSON) نگه می‌دارد؛ UI بر اساس مجوز رندر می‌کند؛ Service هم مجوز را سمت سرورِ داخلی چک می‌کند (دو خط دفاع).
- **امنیت محلی:** رمز کاربران hash؛ ورود با PIN اختیاری برای فروشنده؛ قفل‌سازی عملیات حساس با تأیید دومرحله‌ای UI (الگوی موجود ConfirmDialog گسترش‌یافته).

---

## ۹. مالیات و مؤدیان — محدودیت‌های قانونی

1. نرخ VAT در `tax_rates` ذخیره می‌شود؛ مقدار Seed اولیه بر اساس آخرین نرخ مصوب قانون در زمان پیاده‌سازی تنظیم و در UI با برچسب «قابل تنظیم — پیش از استفاده مطابق آخرین قانون به‌روزرسانی کنید» همراه است (قاعده ۱۰ اجرایی نیازنامه).
2. سند الکترونیکی مؤدیان: ساختار داده و صف ارسال در فاز ۵ ساخته می‌شود؛ **ارسال واقعی فقط با مستندات رسمی سامانه و اطلاعات/کلید خود کاربر** فعال می‌شود. بدون مستند رسمی، ماژول در حالت «آماده» می‌ماند و تب ارسال پیام راهنما می‌دهد.
3. شناسه صیادی چک: فیلد ذخیره + اعتبارسنجی طول/رقم؛ منطق گردش چک مطابق وضعیت‌های رایج سامانه صیادی پیاده و در مستندات درون‌برنامه‌ای توضیح داده می‌شود.

---

## ۱۰. استراتژی مهاجرت (خلاصه اجرایی — جزئیات در ANALYSIS_REPORT.md §۱۰)

- **M0:** قبل از هر تغییر، کپی فایل DB → `backup/pre_migration_<ts>.db`؛ اگر مهاجرت خطا داد، فایل بازگردانی و اپ در وضعیت v2 بالا می‌آید.
- **M1:** Schema v3 کنار v2 (همه جدول‌های جدید با `CREATE TABLE IF NOT EXISTS`)؛ کد فعلی تا پایان فاز ۴ کار می‌کند.
- **M2:** اسکریپت تبدیل داخل `onUpgrade` اتمی: نگاشت کامل جدول‌به‌جدول طبق گزارش تحلیل؛ تولید اسناد افتتاحیه (موجودی، بدهی مشتریان، سرمایه)؛ تبدیل واحد پول با فلگ `app_meta.currency_conv_done` و دیالوگ تأیید کاربر در اولین اجرا؛ در پایان، اجرای خودکار «تراز آزمایشی» — عدم توازن = Rollback.
- **M3:** سوئیچ ماژول‌به‌ماژول با تست هم‌ارزی (خروجی قدیم == جدید روی همان داده) قبل از حذف کد قدیمی.
- **M4:** تغییرنام جدول‌های قدیمی به `legacy_*` و حذف پس از دو نسخه پایدار.

---

## ۱۱. استاندارد کدنویسی و تست

1. **Dart:** `dart format` روی همه فایل‌های جدید (CI فعلی analyze با `--no-fatal-infos` را صفر می‌کنیم در فاز ۸)؛ نام‌گذاری انگلیسی، متن‌های کاربر فارسی؛ کامنت‌های منطق مالی فارسی.
2. **قاعده تراکنش:** هر Service که پول/موجودی را تغییر می‌دهد باید کل تغییر را در یک `drift` transaction و از طریق domain انجام دهد؛ SQL خام فقط در repository.
3. **قاعده تست:** هر قاعده دامنه ≥ ۱ تست واحد (خالص) + هر جریان مالی ≥ ۱ تست سناریو (فروش→تراز→کاردکس). تست‌های مالی با اعداد مرزی (۰، ۱، مقدار بزرگ، برگشت جزئی).
4. **CI:** در تسک T10 مرحله `dart run build_runner build --delete-conflicting-outputs` به Workflow اضافه می‌شود؛ commit حاصل از codegen به repo منتقل می‌شود (بدون وابستگی runtime).
5. **Commit:** تسک‌به‌تسک، پیام مرسومی با شماره تسک (مثلاً `feat(core): T14 money & dual-date primitives`) و تیک TASKS.md در همان کامیت.

---

## ۱۲. تصمیم‌های باز (Open Decisions) و ریسک‌ها

| موضوع | تصمیم فعلی | ریسک/شرط باز شدن |
|---|---|---|
| واحد پول داده فعلی | مبالغ فعلی «تومان» فرض و ×۱۰ به ریال؛ دیالوگ تأیید کاربر در اولین اجرای مهاجرت | اگر کاربر اعلام کند داده‌ها ریال بوده، فلگ بدون تبدیل رد می‌شود |
| نرخ VAT پیش‌فرض | مقدار مطابق آخرین قانون در زمان پیاده‌سازی + هشدار به‌روزرسانی | تغییر قانونی → فقط رکورد `tax_rates` به‌روز می‌شود |
| مؤدیان واقعی | ساختار آماده؛ ارسال فقط با مستند رسمی و کلید کاربر | نبود مستند → ماژول در حالت آماده |
| صیادی | اعتبارسنجی شناسه + گردش وضعیت رایج | اتصال مستقیم به API صیادی خارج از دامنه نسخه اول |
| Flutter ارتقا | قفل روی 3.35.7 | ارتقا در فاز ۹ با تست کامل |
| فروش آنلاین (کانال‌ها) | فقط ثبت وضعیت سفارش آنلاین + کد رهگیری | اتصال به مارکت‌پلیس‌ها نیازمند API رسمی — فاز بعدی نسخه ۲ |

---

**پایان سند طراحی — مبنای اجرای تسک‌های T10 به بعد طبق TASKS.md**
