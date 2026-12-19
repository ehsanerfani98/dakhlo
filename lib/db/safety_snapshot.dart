import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// M0 — Snapshot ایمنی دیتابیس (طبق docs/ARCHITECTURE_DESIGN.md §۱۰)
///
/// قبل از هر تغییر مهاجرتی، کپی کامل فایل DB گرفته می‌شود؛ اگر مهاجرت خطا داد
/// فایل بازگردانی می‌شود و اپ در وضعیت v2 بالا می‌آید («هیچ داده‌ای هرگز از
/// دست نمی‌رود» — قاعده ۴ اجرایی پروژه).
///
/// نکته‌های مهم پیاده‌سازی:
/// * فایل‌های کناری `-wal` و `-shm` هم کپی می‌شوند؛ کپی DB بدون WAL ناقص است.
/// * در بازگردانی، اگر Snapshot فایل WAL نداشت، WAL/SHM قدیمیِ مقصد حتماً حذف
///   می‌شود — در غیر این صورت دیتابیس بازگردانی‌شده خراب می‌شود.
/// * فراخوانی واقعی این کلاس در MigrationStrategy مهاجرت v2→v3 (تسک T13)
///   انجام می‌شود؛ تا آن زمان هیچ مسیر runtime به آن وصل نیست.
class SafetySnapshot {
  SafetySnapshot({this.maxSnapshots = 5});

  /// حداکثر تعداد Snapshot نگه‌داشته‌شده به‌ازای هر «دلیل» — قدیمی‌ها حذف می‌شوند.
  final int maxSnapshots;

  /// پوشه پیش‌فرض پشتیبان: کنار فایل دیتابیس، زیرپوشه «backup».
  Directory defaultBackupDir(File dbFile) =>
      Directory(p.join(dbFile.parent.path, 'backup'));

  /// گرفتن Snapshot از فایل دیتابیس (+ فایل‌های کناری WAL/SHM).
  ///
  /// خروجی: مسیر فایل‌های ساخته‌شده + اطلاعات متادیتا.
  /// [reason] پیشوند نام فایل‌ها (مثل pre_migration).
  SnapshotResult create({
    required File dbFile,
    Directory? backupDir,
    String reason = 'pre_migration',
  }) {
    if (!dbFile.existsSync()) {
      throw StateError('فایل دیتابیس برای Snapshot پیدا نشد: ${dbFile.path}');
    }
    if (dbFile.lengthSync() <= 0) {
      throw StateError(
          'فایل دیتابیس خالی است؛ Snapshot بی‌معنی است: ${dbFile.path}');
    }

    final dir = (backupDir ?? defaultBackupDir(dbFile));
    dir.createSync(recursive: true);

    final baseName = '${reason}_${_formatTs(DateTime.now())}';
    final targetDb = File(p.join(dir.path, '$baseName.db'));

    final copied = <String>[targetDb.path];
    _copyWithVerify(dbFile, targetDb);

    // فایل‌های کناری WAL/SHM — بدون آن‌ها کپی ممکن است ناقص باشد
    for (final suffix in const ['-wal', '-shm']) {
      final side = File('${dbFile.path}$suffix');
      if (side.existsSync()) {
        final targetSide = File('${targetDb.path}$suffix');
        _copyWithVerify(side, targetSide);
        copied.add(targetSide.path);
      }
    }

    // متادیتا در فایل کناری JSON — جدول app_meta هنوز در نسخه v2 نیست
    final metaFile = File(p.join(dir.path, '$baseName.json'));
    final meta = <String, dynamic>{
      'reason': reason,
      'source_path': dbFile.path,
      'created_at_epoch_ms': DateTime.now().millisecondsSinceEpoch,
      'created_at_local': DateTime.now().toIso8601String(),
      'size_bytes': dbFile.lengthSync(),
      'files': [...copied, metaFile.path],
    };
    metaFile.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(meta),
    );
    copied.add(metaFile.path);

    _pruneOldSnapshots(dir, reason);

    return SnapshotResult(
      dbFile: targetDb,
      metaFile: metaFile,
      reason: reason,
      copiedFiles: copied,
    );
  }

  /// فهرست Snapshotهای موجود در یک پوشه (جدید به قدیم).
  List<SnapshotInfo> listSnapshots(Directory backupDir, {String? reason}) {
    if (!backupDir.existsSync()) return const [];
    final result = <SnapshotInfo>[];
    for (final entity in backupDir.listSync()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final meta =
            jsonDecode(entity.readAsStringSync()) as Map<String, dynamic>;
        final r = meta['reason'] as String?;
        if (reason != null && r != reason) continue;
        final dbPath =
            entity.path.substring(0, entity.path.length - '.json'.length);
        final dbFile = File('$dbPath.db');
        result.add(SnapshotInfo(
          dbFile: dbFile,
          metaFile: entity,
          reason: r ?? '',
          createdAt: DateTime.fromMillisecondsSinceEpoch(
            (meta['created_at_epoch_ms'] as num).toInt(),
          ),
          sizeBytes: (meta['size_bytes'] as num).toInt(),
        ));
      } catch (_) {
        // فایل JSON خراب را نادیده می‌گیریم — نباید فهرست را بشکند
      }
    }
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  /// بازگردانی Snapshot روی فایل هدف.
  ///
  /// شرایط فراخوانی: هیچ اتصال بازی به فایل مقصد نباشد (مهاجرت خطا داده و
  /// اپ قرار است در وضعیت v2 بالا بیاید).
  void restore({required File backupDbFile, required File targetDbFile}) {
    if (!backupDbFile.existsSync()) {
      throw StateError('فایل Snapshot پیدا نشد: ${backupDbFile.path}');
    }
    final bak = backupDbFile.path;
    final tgt = targetDbFile.path;

    // اول فایل‌های کناری، بعد فایل اصلی — تا در صورت قطع ناگهانی،
    // فایل اصلی آخرین چیزی باشد که نوشته شده و با فایل‌های کناری سازگار است.
    for (final suffix in const ['-wal', '-shm']) {
      final backupSide = File('$bak$suffix');
      final targetSide = File('$tgt$suffix');
      if (backupSide.existsSync()) {
        _copyWithVerify(backupSide, targetSide);
      } else if (targetSide.existsSync()) {
        // WAL قدیمی با DB بازگردانی‌شده ناسازگار است — حذف اجباری
        targetSide.deleteSync();
      }
    }
    _copyWithVerify(backupDbFile, targetDbFile);
  }

  // ---------- ابزارهای داخلی ----------

  void _copyWithVerify(File source, File target) {
    source.copySync(target.path);
    if (target.lengthSync() != source.lengthSync()) {
      try {
        target.deleteSync();
      } catch (_) {}
      throw StateError('کپی ناقص فایل: ${source.path}');
    }
  }

  void _pruneOldSnapshots(Directory dir, String reason) {
    final snapshots = listSnapshots(dir, reason: reason);
    if (snapshots.length <= maxSnapshots) return;
    for (final old in snapshots.skip(maxSnapshots)) {
      _deleteQuietly(old.dbFile);
      _deleteQuietly(File('${old.dbFile.path}-wal'));
      _deleteQuietly(File('${old.dbFile.path}-shm'));
      _deleteQuietly(old.metaFile);
    }
  }

  void _deleteQuietly(File file) {
    try {
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }

  /// مهر زمانی قابل مرتب‌سازی با میلی‌ثانیه: 20261219_103025_123
  String _formatTs(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    String three(int n) => n.toString().padLeft(3, '0');
    return '${t.year}${two(t.month)}${two(t.day)}_'
        '${two(t.hour)}${two(t.minute)}${two(t.second)}_${three(t.millisecond)}';
  }
}

class SnapshotResult {
  SnapshotResult({
    required this.dbFile,
    required this.metaFile,
    required this.reason,
    required this.copiedFiles,
  });

  final File dbFile;
  final File metaFile;
  final String reason;
  final List<String> copiedFiles;
}

class SnapshotInfo {
  SnapshotInfo({
    required this.dbFile,
    required this.metaFile,
    required this.reason,
    required this.createdAt,
    required this.sizeBytes,
  });

  final File dbFile;
  final File metaFile;
  final String reason;
  final DateTime createdAt;
  final int sizeBytes;
}
