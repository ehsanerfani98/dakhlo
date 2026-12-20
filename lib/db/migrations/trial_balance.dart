// تراز آزمایشی خودکار — تسک T13 (قابلیت بازاستفاده برای T19)
//
// طبق نقشه مهاجرت M2 (گزارش تحلیل §۱۰): «پس از تبدیل، یک تراز آزمایشی خودکار
// اجرا می‌شود؛ اگر سندها متوازن نبودند، Migration خطا می‌دهد و Rollback می‌کند».
//
// دو سطح کنترل (هر دو باید برقرار باشند):
//  ۱. هر سند حسابداری: مجموع بدهکار == مجموع بستانکار == مقادیر ثبت‌شده
//     در فیلدهای total_debit/total_credit سربرگ.
//  ۲. کل دفاتر: جمع بدهکار همه ردیف‌ها == جمع بستانکار همه ردیف‌ها.
library;

import 'package:drift/drift.dart';

import '../app_db.dart';
import 'migration_utils.dart';

/// خروجی بررسی تراز آزمایشی.
class TrialBalanceReport {
  const TrialBalanceReport({
    required this.entryCount,
    required this.lineCount,
    required this.totalDebit,
    required this.totalCredit,
  });

  final int entryCount;
  final int lineCount;
  final int totalDebit;
  final int totalCredit;

  bool get isBalanced => totalDebit == totalCredit;

  @override
  String toString() =>
      'TrialBalanceReport(entries: $entryCount, lines: $lineCount, '
      'debit: $totalDebit, credit: $totalCredit, '
      'balanced: $isBalanced)';
}

/// راستی‌آزما تراز آزمایشی — بدون حالت، فقط خواندنی.
class TrialBalance {
  TrialBalance._();

  /// بررسی کامل دفاتر؛ در صورت عدم توازن [TrialBalanceException] پرتاب
  /// می‌شود (در مهاجرت یعنی Rollback کل تراکنش).
  ///
  /// [db] دیتابیس Drift؛ در تراکنشِ مهاجرت صدا زده می‌شود تا روی دادهِ
  /// در-حال-تبدیل کار کند.
  static Future<TrialBalanceReport> checkAll(AppDb db) async {
    // ---- سطح ۱: هر سند جداگانه ----
    final entries = await db.customSelect(
      '''
      SELECT id, voucher_no, total_debit, total_credit,
             (SELECT COALESCE(SUM(debit), 0)  FROM journal_lines WHERE entry_id = journal_entries.id) AS sum_debit,
             (SELECT COALESCE(SUM(credit), 0) FROM journal_lines WHERE entry_id = journal_entries.id) AS sum_credit
      FROM journal_entries
      ''',
    ).get();

    int globalDebit = 0;
    int globalCredit = 0;
    int lineCount = 0;

    for (final row in entries) {
      final id = row.data['id'] as int;
      final voucherNo = row.data['voucher_no'] as int;
      final storedDebit = (row.data['total_debit'] ?? 0) as int;
      final storedCredit = (row.data['total_credit'] ?? 0) as int;
      final sumDebit = (row.data['sum_debit'] ?? 0) as int;
      final sumCredit = (row.data['sum_credit'] ?? 0) as int;
      lineCount += await db.customSelect(
        'SELECT COUNT(*) AS c FROM journal_lines WHERE entry_id = ?',
        variables: [Variable.withInt(id)],
      ).get().then((r) => (r.first.data['c'] ?? 0) as int);

      if (sumDebit != sumCredit) {
        throw TrialBalanceException(
          'سند حسابداری شماره $voucherNo متوازن نیست — بدهکار: $sumDebit، '
          'بستانکار: $sumCredit (اختلاف ${sumDebit - sumCredit})',
          details: {'entry_id': id, 'voucher_no': voucherNo},
        );
      }
      if (storedDebit != sumDebit || storedCredit != sumCredit) {
        throw TrialBalanceException(
          'مجموع ثبت‌شده سربرگ سند $voucherNo با ردیف‌ها نمی‌خواند — '
          'سربرگ: $storedDebit/$storedCredit، ردیف‌ها: $sumDebit/$sumCredit',
          details: {'entry_id': id, 'voucher_no': voucherNo},
        );
      }
      globalDebit += sumDebit;
      globalCredit += sumCredit;
    }

    // ---- سطح ۲: کل دفاتر ----
    if (globalDebit != globalCredit) {
      throw TrialBalanceException(
        'تراز آزمایشی کل برقرار نیست — جمع بدهکار: $globalDebit، '
        'جمع بستانکار: $globalCredit (اختلاف ${globalDebit - globalCredit})',
      );
    }

    return TrialBalanceReport(
      entryCount: entries.length,
      lineCount: lineCount,
      totalDebit: globalDebit,
      totalCredit: globalCredit,
    );
  }
}

/// خطای عدم توازن — در مهاجرت موجب Rollback کامل می‌شود.
class TrialBalanceException extends MigrationException {
  TrialBalanceException(super.message, {super.details});
}
