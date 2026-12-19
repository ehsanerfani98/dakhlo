// جدول‌های طرف حساب — Schema نسخه ۳
// طبق docs/ARCHITECTURE_DESIGN.md §۴.۲
// مانده هر طرف حساب هرگز فیلد ذخیره‌شده نیست؛ همیشه از دفاتر حسابداری و
// پرداخت‌ها محاسبه می‌شود (View + Query شمارنده).
import 'package:drift/drift.dart';

import 'common.dart';

/// طرف حساب کامل — جایگزین جدول customers فعلی + تأمین‌کننده واقعی.
/// [kind] customer/supplier/both — [creditLimit] ریال، فقط با [creditEnabled].
@DataClassName('Party')
@TableIndex(name: 'idx_parties_kind', columns: {#kind})
@TableIndex(name: 'idx_parties_code', columns: {#code})
class Parties extends Table with IdTimestamps {
  TextColumn get kind => text().withDefault(const Constant('customer'))();
  TextColumn get code => text().nullable()();
  TextColumn get fullName => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get phone2 => text().nullable()();
  TextColumn get address => text().nullable()();
  TextColumn get city => text().nullable()();
  TextColumn get nationalId => text().nullable()();
  TextColumn get economicCode => text().nullable()();
  IntColumn get creditLimit => integer().withDefault(const Constant(0))();
  BoolColumn get creditEnabled =>
      boolean().withDefault(const Constant(false))();
  TextColumn get note => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

/// تماس‌های چندگانه طرف حساب (موبایل/تلفن/ایمیل/تلگرام و ...).
class PartyContacts extends Table with IdTimestamps {
  IntColumn get partyId =>
      integer().customConstraint('REFERENCES parties(id) ON DELETE RESTRICT')();
  TextColumn get kind => text()(); // phone/mobile/email/telegram/other
  TextColumn get value => text()();
}
