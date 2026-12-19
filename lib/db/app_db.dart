import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

part 'app_db.g.dart';

/// دیتابیس اصلی «حسابینو» نسخه ۳ — موتور Drift روی SQLite
///
/// فاز T10: زیرساخت خالی بدون جدول. جدول‌های Schema نسخه ۳ در تسک T11
/// (مطابق docs/ARCHITECTURE_DESIGN.md) به همین کلاس اضافه می‌شوند.
///
/// مسیر فایل عمداً همان فایل فعلی برنامه (`dakhlo_v1.db`) است تا مهاجرت
/// درجا (v2→v3) طبق فاز M1–M2 نقشه مهاجرت، بدون ساخت فایل دوم انجام شود.
/// تا پیش از سوئیچ ماژول‌ها (فاز M3)، هیچ ویجتی مستقیماً از این کلاس
/// استفاده نمی‌کند و کد فعلی sqflite به کار خودش ادامه می‌دهد.
@DriftDatabase(tables: [])
class AppDb extends _$AppDb {
  AppDb() : super(_openConnection());

  // نسخه Schema جدید (v3). مهاجرت از user_version فعلی (2) در T11/T13
  // با MigrationStrategy سفارشی پیاده می‌شود.
  @override
  int get schemaVersion => 3;
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    // همان مسیر دیتابیس فعلی (getDatabasesPath پکیج sqflite) برای هم‌زیستی
    // و مهاجرت درجا؛ در T11 بازشدن با روشن بودن foreign_keys انجام می‌شود.
    final dir = Directory(await getDatabasesPath());
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File(p.join(dir.path, 'dakhlo_v1.db'));
    return NativeDatabase.createInBackground(file);
  });
}
