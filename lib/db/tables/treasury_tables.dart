// جدول‌های خزانه‌داری — Schema نسخه ۳
// طبق docs/ARCHITECTURE_DESIGN.md §۴.۶
// دریافت/پرداخت/انتقال مستقل + تسویه چندفاکتوری از طریق doc_payments.
// چک با گردش کامل مطابق سامانه صیادی.
import 'package:drift/drift.dart';

import 'common.dart';

/// صندوق/بانک/کارتخوان چندگانه.
@TableIndex(name: 'idx_cash_accounts_kind', columns: {#kind})
class CashAccounts extends Table with IdTimestamps {
  TextColumn get nameFa => text()();
  TextColumn get kind =>
      text().withDefault(const Constant('cash'))(); // cash/bank/pos
  TextColumn get bankName => text().nullable()();
  TextColumn get accountNo => text().nullable()();
  TextColumn get iban => text().nullable()();
  TextColumn get posSerial => text().nullable()();
  IntColumn get openingBalance => integer().withDefault(const Constant(0))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

/// دریافت/پرداخت/انتقال مستقل؛ اتصال به اسناد از طریق doc_payments.
/// [numberSeq] شماره ترتیبی رسید/پرداخت از number_sequences.
@TableIndex(name: 'idx_payments_date', columns: {#dateG})
@TableIndex(name: 'idx_payments_party', columns: {#partyId})
@TableIndex(name: 'idx_payments_account', columns: {#cashAccountId})
class Payments extends Table with IdTimestamps {
  TextColumn get kind => text()(); // receipt/payment/transfer
  IntColumn get partyId => integer().nullable().customConstraint(
        'REFERENCES parties(id) ON DELETE RESTRICT',
      )();
  IntColumn get cashAccountId => integer().nullable().customConstraint(
        'REFERENCES cash_accounts(id) ON DELETE RESTRICT',
      )();
  IntColumn get targetCashAccountId => integer().nullable().customConstraint(
        'REFERENCES cash_accounts(id) ON DELETE RESTRICT',
      )(); // فقط انتقال
  TextColumn get method =>
      text().nullable()(); // cash/card_transfer/pos/check/other
  IntColumn get amount => integer()(); // ریال
  TextColumn get dateG => text()();
  TextColumn get dateJ => text()();
  IntColumn get refDocId => integer().nullable().customConstraint(
        'REFERENCES documents(id) ON DELETE RESTRICT',
      )();
  TextColumn get note => text().nullable()();
  TextColumn get status => text().nullable()();
  IntColumn get numberSeq => integer().nullable()();
}

/// ماژول چک کامل مطابق صیادی (T32).
/// [sayadiId] شناسه صیادی ۱۶ رقمی — اعتبارسنجی طول/رقم در دامنه (T14/T32).
/// [status] in_hand/deposited/endorsed/transferred/cashed/bounced/canceled/
/// returned_to_issuer.
@TableIndex(name: 'idx_checks_status', columns: {#status})
@TableIndex(name: 'idx_checks_due', columns: {#dueDateG})
@TableIndex(name: 'idx_checks_party', columns: {#partyId})
class Checks extends Table with IdTimestamps {
  TextColumn get direction => text()(); // received/issued
  IntColumn get partyId => integer().nullable().customConstraint(
        'REFERENCES parties(id) ON DELETE RESTRICT',
      )();
  IntColumn get cashAccountId => integer().nullable().customConstraint(
        'REFERENCES cash_accounts(id) ON DELETE RESTRICT',
      )();
  TextColumn get sayadiId => text().nullable()();
  TextColumn get checkNo => text().nullable()();
  TextColumn get bankName => text().nullable()();
  TextColumn get branch => text().nullable()();
  TextColumn get dueDateG => text().nullable()();
  TextColumn get dueDateJ => text().nullable()();
  IntColumn get amount => integer()(); // ریال
  TextColumn get status => text().withDefault(const Constant('in_hand'))();
  IntColumn get holderPartyId => integer().nullable().customConstraint(
        'REFERENCES parties(id) ON DELETE RESTRICT',
      )(); // دارنده فعلی پس از خرج‌کردن
  IntColumn get linkedDocId => integer().nullable().customConstraint(
        'REFERENCES documents(id) ON DELETE RESTRICT',
      )();
  IntColumn get linkedPaymentId => integer().nullable().customConstraint(
        'REFERENCES payments(id) ON DELETE RESTRICT',
      )();
  TextColumn get bounceReason => text().nullable()();
}
