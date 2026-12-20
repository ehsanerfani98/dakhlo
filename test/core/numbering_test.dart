// تست شماره‌گذاری خالص (scope/قالب) و ثابت‌های دامنه — تسک T14
// پوشش: قالب scope هم‌تراز با Seed، قالب‌بندی شماره، مشخصات پیش‌فرض،
// هم‌خوانی کدهای enum با مقادیر ذخیره‌سازی Schema/Seed و اعتبارسنج
// شناسه صیادی.
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabinoo/core/constants/domain_constants.dart';
import 'package:hesabinoo/core/numbering/numbering.dart';
import 'package:hesabinoo/core/validation/validators.dart';

void main() {
  group('NumberScopes — قالب scope', () {
    test('اسناد تجاری — «نوع:سال»', () {
      expect(
        NumberScopes.document(DocType.salesInvoice.code, 1405),
        'sales_invoice:1405',
      );
      expect(
        NumberScopes.document(DocType.transfer.code, 1404),
        'transfer:1404',
      );
    });

    test('سند حسابداری و خزانه', () {
      expect(NumberScopes.voucher(1405), 'voucher:1405');
      expect(NumberScopes.paymentReceipt(1405), 'payment_receipt:1405');
      expect(NumberScopes.paymentIssued(1405), 'payment_issued:1405');
    });

    test('کاردکس انبار — سراسری', () {
      expect(NumberScopes.stockMove, 'stock_move');
    });
  });

  group('NumberFormatter', () {
    test('بدون پیشوند — صفر پیش‌برنده', () {
      expect(NumberFormatter.format(null, 1, 5), '00001');
      expect(NumberFormatter.format('', 42, 5), '00042');
    });

    test('با پیشوند', () {
      expect(NumberFormatter.format('REC', 1, 5), 'REC00001');
      expect(NumberFormatter.format('PAY', 123, 5), 'PAY00123');
    });

    test('شماره بزرگ‌تر از پدینگ — کوتاه نمی‌شود', () {
      expect(NumberFormatter.format(null, 123456, 5), '123456');
    });

    test('پدینگ صفر', () {
      expect(NumberFormatter.format(null, 7, 0), '7');
    });

    test('ورودی نامعتبر رد می‌شود', () {
      expect(
        () => NumberFormatter.format(null, -1, 5),
        throwsArgumentError,
      );
      expect(
        () => NumberFormatter.format(null, 1, -1),
        throwsArgumentError,
      );
    });
  });

  group('AllocatedNumber', () {
    test('قالب نهایی از مشخصات', () {
      final n = const AllocatedNumber(
        scope: 'payment_receipt:1405',
        number: 5,
        prefix: 'REC',
        padding: 5,
      );
      expect(n.formatted, 'REC00005');
      expect(n.toString(), contains('payment_receipt:1405'));
    });
  });

  group('Spec پیش‌فرض — هم‌تراز با Seed', () {
    test('دریافت/پرداخت پیشوند REC/PAY دارند', () {
      expect(NumberScopes.defaultSpec('payment_receipt:1405'), ('REC', 5));
      expect(NumberScopes.defaultSpec('payment_issued:1405'), ('PAY', 5));
    });

    test('کاردکس — ۷ رقم بدون پیشوند', () {
      expect(NumberScopes.defaultSpec('stock_move'), (null, 7));
    });

    test('بقیه scope ها — ۵ رقم بدون پیشوند', () {
      expect(NumberScopes.defaultSpec('sales_invoice:1405'), (null, 5));
      expect(NumberScopes.defaultSpec('voucher:1405'), (null, 5));
    });
  });

  group('ثابت‌های دامنه — هم‌خوانی با Schema/Seed', () {
    test('DocType هر ۱۲ نوع شماره‌دار را پوشش می‌دهد', () {
      const expected = {
        'sales_invoice',
        'purchase_invoice',
        'pre_invoice_sales',
        'pre_invoice_purchase',
        'order_sales',
        'order_purchase',
        'sales_return',
        'purchase_return',
        'opening_stock',
        'adjustment_in',
        'adjustment_out',
        'transfer',
      };
      expect(DocType.values.map((d) => d.code).toSet(), expected);
    });

    test('enumFromCode — رفت‌وبرگشت برای همه enum ها', () {
      // رفت‌وبرگشت عمومی روی هر خانواده
      void roundtrip<T extends Enum>(List<T> values) {
        for (final v in values) {
          final code = (v as CodedEnum).code;
          final back = enumFromCode(values, code);
          expect(back, v, reason: '$T/$code');
          expect(enumFaOf(values, code), (v as CodedEnum).fa);
        }
        expect(enumFromCode(values, '__unknown__'), isNull);
        expect(enumFaOf(values, '__unknown__'), isNull);
      }

      roundtrip(DocType.values);
      roundtrip(DocStatus.values);
      roundtrip(DocPaymentKind.values);
      roundtrip(ChargeKind.values);
      roundtrip(ChargeAllocation.values);
      roundtrip(InstallmentStatus.values);
      roundtrip(OnlineOrderStatus.values);
      roundtrip(PaymentDirection.values);
      roundtrip(PaymentMethod.values);
      roundtrip(CashAccountKind.values);
      roundtrip(CheckDirection.values);
      roundtrip(CheckStatus.values);
      roundtrip(PartyKind.values);
      roundtrip(ContactKind.values);
      roundtrip(ProductKind.values);
      roundtrip(ValuationMethod.values);
      roundtrip(PriceKind.values);
      roundtrip(AccountKind.values);
      roundtrip(AccountNature.values);
      roundtrip(JournalKind.values);
      roundtrip(JournalStatus.values);
      roundtrip(FiscalStatus.values);
    });

    test('برچسب فارسی همه مقادیر غیرتهی است', () {
      for (final v in CheckStatus.values) {
        expect(v.fa.isNotEmpty, isTrue, reason: v.code);
      }
      for (final v in DocType.values) {
        expect(v.fa.isNotEmpty, isTrue, reason: v.code);
      }
    });
  });

  group('SayadiIdValidator', () {
    test('۱۶ رقم معتبر — بدون خطا و نرمال', () {
      expect(SayadiIdValidator.validate('1234567890123456'), isNull);
      expect(SayadiIdValidator.normalize('1234-5678-9012-3456'),
          '1234567890123456');
    });

    test('ارقام فارسی و فاصله نرمال می‌شود', () {
      expect(
        SayadiIdValidator.normalize('۱۲۳۴ ۵۶۷۸ ۹۰۱۲ ۳۴۵۶'),
        '1234567890123456',
      );
      expect(
        SayadiIdValidator.validate('۱۲۳۴۵۶۷۸۹۰۱۲۳۴۵۶'),
        isNull,
      );
    });

    test('طول غلط — پیام فارسی با تعداد وارد‌شده', () {
      final msg = SayadiIdValidator.validate('123456789012345');
      expect(msg, isNotNull);
      expect(msg, contains('۱۶ رقم'));
      expect(msg, contains('۱۵'));
    });

    test('حرف غیررقمی رد می‌شود', () {
      expect(
          SayadiIdValidator.validate('12345678901234ab'), contains('فقط رقم'));
    });

    test('خالی — اختیاری بی‌خطا، الزامی با خطا', () {
      expect(SayadiIdValidator.validate(null), isNull);
      expect(SayadiIdValidator.validate('   '), isNull);
      expect(
          SayadiIdValidator.validate(null, required: true), contains('الزامی'));
    });
  });
}
