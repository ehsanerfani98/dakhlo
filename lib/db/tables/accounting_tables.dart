// جدول‌های حسابداری — Schema نسخه ۳ (قلب مالی سیستم)
// طبق docs/ARCHITECTURE_DESIGN.md §۴.۷
// Invariantها: توازن بدهکار/بستانکار در سرویس اجباری؛ سند قطعی هرگز حذف
// نمی‌شود؛ postable فقط معین/تفصیلی؛ سال بسته بدون ثبت جدید.
// همه ردیف‌های سند با CHECK(debit = 0 OR credit = 0) در سطح دیتابیس محافظت می‌شوند.
import 'package:drift/drift.dart';

import 'common.dart';

/// درخت سرفصل مطابق استاندارد ایران: گروه/کل/معین/تفصیلی/تفصیلی شناور.
/// [code] سلسله‌مراتبی و یکتا (مثل 1101، 110101 و ...).
@DataClassName('Account')
@TableIndex(name: 'idx_accounts_parent', columns: {#parentId})
@TableIndex(name: 'idx_accounts_kind', columns: {#kind})
class Accounts extends Table with IdTimestamps {
  TextColumn get code => text().unique()();
  TextColumn get titleFa => text()();
  // group/kol/moein/tafsili/tafsili_shanavar
  TextColumn get kind => text()();
  IntColumn get parentId => integer().nullable().customConstraint(
        'REFERENCES accounts(id) ON DELETE RESTRICT',
      )();
  IntColumn get level => integer()(); // 1..5
  TextColumn get nature => text().nullable()(); // debtor/creditor
  BoolColumn get isPostable => boolean().withDefault(const Constant(false))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  TextColumn get groupCode => text().nullable()();
  TextColumn get kolCode => text().nullable()();
}

/// اتصال تفصیلی‌ها به سرفصل‌ها (مشتری/تأمین‌کننده/کالا/بانک به حساب مربوطه).
@TableIndex(name: 'idx_account_relations_account', columns: {#accountId})
@TableIndex(name: 'idx_account_relations_tafsili', columns: {#tafsiliId})
class AccountRelations extends Table with IdTimestamps {
  IntColumn get accountId => integer().customConstraint(
        'REFERENCES accounts(id) ON DELETE RESTRICT',
      )();
  IntColumn get tafsiliId => integer().customConstraint(
        'REFERENCES accounts(id) ON DELETE RESTRICT',
      )();
  TextColumn get kind => text().nullable()();
}

/// سربرگ سند حسابداری — voucher_no ترتیبی و یکتا به‌ازای سال مالی.
/// [kind] manual/auto_opening/auto_doc/auto_adjust/auto_closing
/// [status] draft/temporary/final
@TableIndex(name: 'idx_journal_entries_date', columns: {#dateG})
@TableIndex(name: 'idx_journal_entries_doc', columns: {#docId})
class JournalEntries extends Table with IdTimestamps {
  IntColumn get voucherNo => integer()();
  IntColumn get fiscalYearId => integer().customConstraint(
        'REFERENCES fiscal_years(id) ON DELETE RESTRICT',
      )();
  TextColumn get dateG => text()();
  TextColumn get dateJ => text()();
  TextColumn get kind => text()();
  IntColumn get docId => integer().nullable().customConstraint(
        'REFERENCES documents(id) ON DELETE RESTRICT',
      )();
  TextColumn get descriptionFa => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('draft'))();
  BoolColumn get isBalanced => boolean().withDefault(const Constant(false))();
  IntColumn get totalDebit => integer().withDefault(const Constant(0))();
  IntColumn get totalCredit => integer().withDefault(const Constant(0))();
  IntColumn get createdBy => integer().nullable().customConstraint(
        'REFERENCES users(id) ON DELETE RESTRICT',
      )();
  IntColumn get postedAt => integer().nullable()(); // epoch ms

  @override
  List<Set<Column>> get uniqueKeys => [
        {voucherNo, fiscalYearId}
      ];
}

/// ردیف سند حسابداری — دوطرفه اجباری در سطح دیتابیس:
/// CHECK(debit = 0 OR credit = 0)؛ توازن کل سند در سرویس کنترل می‌شود.
@TableIndex(name: 'idx_journal_lines_entry', columns: {#entryId})
@TableIndex(name: 'idx_journal_lines_account', columns: {#accountId})
class JournalLines extends Table with IdTimestamps {
  IntColumn get entryId => integer().customConstraint(
        'REFERENCES journal_entries(id) ON DELETE RESTRICT',
      )();
  IntColumn get lineNo => integer()();
  IntColumn get accountId => integer().customConstraint(
        'REFERENCES accounts(id) ON DELETE RESTRICT',
      )();
  IntColumn get kolId => integer().nullable().customConstraint(
        'REFERENCES accounts(id) ON DELETE RESTRICT',
      )();
  IntColumn get moeinId => integer().nullable().customConstraint(
        'REFERENCES accounts(id) ON DELETE RESTRICT',
      )();
  IntColumn get tafsiliId => integer().nullable().customConstraint(
        'REFERENCES accounts(id) ON DELETE RESTRICT',
      )();
  IntColumn get tafsiliShanavarId => integer().nullable().customConstraint(
        'REFERENCES accounts(id) ON DELETE RESTRICT',
      )();
  TextColumn get description => text().nullable()();
  IntColumn get debit => integer().withDefault(const Constant(0))(); // ریال
  IntColumn get credit => integer().withDefault(const Constant(0))(); // ریال

  @override
  List<String> get customConstraints => const [
        'CHECK (debit = 0 OR credit = 0)',
      ];
}

/// قواعد ارسال قابل تنظیم — سرویس ارسال بر اساس آن‌ها سند حسابداری می‌سازد
/// (T34). هیچ قاعده‌ای در کد هاردکد نمی‌شود.
@TableIndex(name: 'idx_posting_rules_event', columns: {#event})
class PostingRules extends Table with IdTimestamps {
  // sale_cash/sale_credit/cogs/purchase/purchase_return/sales_return/
  // payment_receipt/payment_issued/check_bounced/expense/...
  TextColumn get event => text()();
  IntColumn get debitAccountId => integer().nullable().customConstraint(
        'REFERENCES accounts(id) ON DELETE RESTRICT',
      )();
  IntColumn get creditAccountId => integer().nullable().customConstraint(
        'REFERENCES accounts(id) ON DELETE RESTRICT',
      )();
  TextColumn get tafsiliSource => text().nullable()();
  IntColumn get priority => integer().withDefault(const Constant(0))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}
