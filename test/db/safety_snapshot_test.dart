// تست Snapshot ایمنی (M0) — تسک T11
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabinoo/db/safety_snapshot.dart';

void main() {
  late Directory tempDir;
  final snapshot = SafetySnapshot(maxSnapshots: 3);

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('hesabinoo_snap_test');
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  File writeDb(String name, List<int> bytes) {
    final f = File('${tempDir.path}/$name');
    f.writeAsBytesSync(bytes);
    return f;
  }

  test('Snapshot از فایل DB با متادیتا گرفته می‌شود', () {
    final dbFile = writeDb('dakhlo_v1.db', List.generate(4096, (i) => i % 256));
    final result = snapshot.create(dbFile: dbFile, reason: 'pre_migration');

    expect(result.dbFile.existsSync(), isTrue);
    expect(result.dbFile.lengthSync(), 4096);
    expect(result.dbFile.parent.path, '${tempDir.path}/backup');
    expect(result.dbFile.uri.pathSegments.last, startsWith('pre_migration_'));

    final meta =
        jsonDecode(result.metaFile.readAsStringSync()) as Map<String, dynamic>;
    expect(meta['reason'], 'pre_migration');
    expect(meta['size_bytes'], 4096);
    expect(meta['source_path'], dbFile.path);
    expect((meta['files'] as List).length, result.copiedFiles.length);
  });

  test('فایل‌های کناری WAL/SHM همراه DB کپی می‌شوند', () {
    final dbFile = writeDb('dakhlo_v1.db', List.filled(1024, 7));
    File('${dbFile.path}-wal').writeAsBytesSync(List.filled(256, 1));
    File('${dbFile.path}-shm').writeAsBytesSync(List.filled(64, 2));

    final result = snapshot.create(dbFile: dbFile);
    expect(result.copiedFiles.length, 4); // db + wal + shm + json
    expect(File('${result.dbFile.path}-wal').lengthSync(), 256);
    expect(File('${result.dbFile.path}-shm').lengthSync(), 64);
  });

  test('فایل DB خالی یا ناموجود خطای واضح می‌دهد', () {
    expect(
      () => snapshot.create(
        dbFile: File('${tempDir.path}/not_exist.db'),
      ),
      throwsStateError,
    );
    final empty = writeDb('empty.db', []);
    expect(() => snapshot.create(dbFile: empty), throwsStateError);
  });

  test('بازگردانی فایل هدف را به وضعیت Snapshot برمی‌گرداند', () {
    final original = List.generate(2048, (i) => i % 251);
    final dbFile = writeDb('dakhlo_v1.db', original);
    final result = snapshot.create(dbFile: dbFile);

    // خراب‌کردن فایل زنده + ساختن WAL بی‌ربط
    dbFile.writeAsBytesSync(List.filled(100, 9));
    File('${dbFile.path}-wal').writeAsBytesSync(List.filled(50, 5));

    snapshot.restore(backupDbFile: result.dbFile, targetDbFile: dbFile);

    expect(dbFile.readAsBytesSync(), original);
    // WAL قدیمی باید حذف شده باشد (Snapshot فایل WAL ندارد)
    expect(File('${dbFile.path}-wal').existsSync(), isFalse);
  });

  test('بازگردانی با WAL همراه Snapshot هم درست کار می‌کند', () {
    final dbFile = writeDb('dakhlo_v1.db', List.filled(512, 1));
    final result = snapshot.create(dbFile: dbFile);
    File('${result.dbFile.path}-wal').writeAsBytesSync(List.filled(128, 3));

    dbFile.writeAsBytesSync(List.filled(10, 4));
    snapshot.restore(backupDbFile: result.dbFile, targetDbFile: dbFile);

    expect(dbFile.lengthSync(), 512);
    expect(File('${dbFile.path}-wal').lengthSync(), 128);
  });

  test('پیرینگ: فقط آخرین N snapshot هر دلیل نگه داشته می‌شود', () async {
    final dbFile = writeDb('dakhlo_v1.db', List.filled(256, 1));
    final names = <String>[];
    for (var i = 0; i < 5; i++) {
      final r = snapshot.create(dbFile: dbFile, reason: 'pre_migration');
      names.add(r.dbFile.uri.pathSegments.last);
      await Future<void>.delayed(const Duration(milliseconds: 3));
    }
    final remaining = snapshot.listSnapshots(
      Directory('${tempDir.path}/backup'),
      reason: 'pre_migration',
    );
    expect(remaining.length, 3);
    // جدیدترین‌ها باقی مانده‌اند
    expect(remaining.first.dbFile.uri.pathSegments.last, names.last);
  });

  test('فهرست Snapshotها به ترتیب جدید به قدیم است', () async {
    final dbFile = writeDb('dakhlo_v1.db', List.filled(256, 1));
    snapshot.create(dbFile: dbFile, reason: 'a');
    await Future<void>.delayed(const Duration(milliseconds: 3));
    snapshot.create(dbFile: dbFile, reason: 'a');
    final list = snapshot.listSnapshots(Directory('${tempDir.path}/backup'));
    expect(list.length, 2);
    expect(
      list[0].createdAt.isAfter(list[1].createdAt) ||
          !list[0].createdAt.isBefore(list[1].createdAt),
      isTrue,
    );
  });
}
