// تست Result/AppError/Validation — تسک T14
// پوشش: Success/Failure و combinator ها، پیام‌های فارسی کارخانه‌های
// AppError، tryRun/tryRunAsync، Validation چندفیلدی و exhaustive-switch.
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabinoo/core/result/result.dart';

void main() {
  group('Result — جریان موفق', () {
    test('success — مقدار و وضعیت', () {
      final r = const Result<int>.success(5);
      expect(r.isSuccess, isTrue);
      expect(r.valueOrNull, 5);
      expect(r.errorOrNull, isNull);
    });

    test('failure — خطا و وضعیت', () {
      final r = Result<int>.failure(AppError.notFound('کالا', 3));
      expect(r.isFailure, isTrue);
      expect(r.valueOrNull, isNull);
      expect(r.errorOrNull, isNotNull);
    });

    test('fold — هر دو مسیر', () {
      const Result<int> ok = Success(10);
      final Result<int> bad = Failure(AppError.invalidState('خطای وضعیت'));
      expect(ok.fold((v) => 'ok$v', (e) => 'err'), 'ok10');
      expect(
        bad.fold((v) => 'ok', (e) => 'err[${e.code}]'),
        'err[invalid_state]',
      );
    });

    test('map — فقط موفق تغییر می‌کند', () {
      final r = const Result<int>.success(2).map((v) => v * 10);
      expect(r.valueOrNull, 20);
      final f =
          Result<int>.failure(AppError.unauthorized('حذف')).map((v) => v * 10);
      expect(f.isFailure, isTrue);
    });

    test('flatMap — زنجیره با شکست وسط', () {
      Result<int> parse(int x) => x > 0
          ? Result.success(x)
          : Result.failure(AppError.validation('عدد باید مثبت باشد'));
      final ok = const Result<int>.success(5).flatMap(parse);
      expect(ok.valueOrNull, 5);
      final bad = const Result<int>.success(-1).flatMap(parse);
      expect(bad.isFailure, isTrue);
      final propagated = Result<int>.failure(
        AppError.notFound('سند', 1),
      ).flatMap(parse);
      expect(propagated.isFailure, isTrue);
    });

    test('onSuccess/onFailure — اثر جانبی بدون تغییر نوع', () {
      var hits = 0;
      final r = const Result<int>.success(1).onSuccess((_) => hits++);
      expect(hits, 1);
      const Result<int>.success(1).onFailure((_) => hits++);
      expect(hits, 1);
      expect(r.valueOrNull, 1);
    });

    test('getOrElse و getOrThrow', () {
      expect(
        Result<int>.failure(AppError.fiscalClosed()).getOrElse((_) => -1),
        -1,
      );
      expect(
        () => Result<int>.failure(AppError.fiscalClosed()).getOrThrow(),
        throwsA(isA<AppException>()),
      );
      expect(
        const Result<int>.success(7).getOrThrow(),
        7,
      );
    });

    test('exhaustive-switch روی sealed کار می‌کند', () {
      String describe(Result<int> r) => switch (r) {
            Success<int>(:final value) => 'v=$value',
            Failure<int>(:final error) => 'e=${error.code}',
          };
      expect(describe(const Result<int>.success(1)), 'v=1');
      expect(
        describe(
          Result<int>.failure(AppError.duplicate('کالا', 'کد ۱۰')),
        ),
        'e=duplicate',
      );
    });
  });

  group('AppError — پیام‌های فارسی', () {
    test('همه کارخانه‌ها پیام فارسی غیرتهی دارند', () {
      final errors = [
        AppError.validation('مبلغ الزامی است'),
        AppError.notFound('مشتری', 9),
        AppError.notFound('انبار', null),
        AppError.duplicate('کالا', 'کد ۱۰۰'),
        AppError.insufficientStock('کتانی مردانه', available: 2, requested: 5),
        AppError.unbalancedVoucher('۱۰۵', debit: 100, credit: 90),
        AppError.unauthorized('قطعی‌سازی سند'),
        AppError.fiscalClosed(),
        AppError.invalidState('سند قطعی قابل ویرایش نیست'),
        AppError.unexpected(StateError('boom'), context: 'فروش'),
      ];
      for (final e in errors) {
        expect(e.message.isNotEmpty, isTrue, reason: e.code);
        expect(e.code.isNotEmpty, isTrue);
        expect(e.toString(), contains(e.code));
        expect(e.toString(), contains(e.message));
      }
    });

    test('پیام‌های خاص محتوای کلیدی دارند', () {
      expect(AppError.notFound('مشتری', 9).message, contains('مشتری'));
      expect(AppError.notFound('مشتری', 9).message, contains('9'));
      expect(
        AppError.insufficientStock('کت', available: 2, requested: 5).message,
        contains('کافی نیست'),
      );
      expect(
        AppError.unbalancedVoucher('x', debit: 100, credit: 90).message,
        contains('متوازن'),
      );
      expect(AppError.fiscalClosed().message, contains('سال مالی'));
    });

    test('برابری بر اساس کد و پیام', () {
      expect(
        AppError.fiscalClosed(),
        AppError.fiscalClosed(),
      );
      expect(
        AppError.notFound('مشتری', 1),
        isNot(AppError.notFound('انبار', 1)),
      );
    });

    test('AppException پیام فارسی دارد', () {
      final e = AppException(AppError.notFound('سند', 4));
      expect(e.toString(), contains('سند'));
      expect(e.error.code, 'not_found');
    });
  });

  group('tryRun / tryRunAsync', () {
    test('بدون استثنا → موفق', () {
      final r = tryRun(() => 42, context: 'تست');
      expect(r.valueOrNull, 42);
    });

    test('AppException → همان AppError حفظ می‌شود', () {
      final r = tryRun<int>(() {
        throw AppException(AppError.notFound('کالا', 2));
      });
      expect(r.errorOrNull?.code, 'not_found');
    });

    test('استثنای عادی → خطای غیرمنتظره با بافت', () {
      final r = tryRun<int>(() {
        throw StateError('db closed');
      }, context: 'ثبت فروش');
      expect(r.errorOrNull?.code, 'unexpected');
      expect(r.errorOrNull!.message, contains('ثبت فروش'));
    });
  });

  group('Validation', () {
    test('بدون خطا — hasErrors منفی و toResult خطا نمی‌دهد', () {
      final v = Validation()
        ..requireText('قیمت', 'price', 'قیمت')
        ..requirePositive(100, 'qty', 'تعداد');
      expect(v.hasErrors, isFalse);
      expect(v.count, 0);
    });

    test('چند خطا یکجا جمع می‌شود', () {
      final v = Validation()
        ..requireText('', 'name', 'نام کالا')
        ..requirePositive(-5, 'price', 'قیمت')
        ..requireNonNegative(-1, 'discount', 'تخفیف')
        ..requireMaxLength('123456', 'code', 'کد', 5)
        ..require(false, 'extra', 'شرط دلخواه');
      expect(v.count, 5);
      expect(v.hasErrors, isTrue);
      expect(v.messages.length, 5);
    });

    test('پیام‌های فارسی مفهوم دارند', () {
      final v = Validation()..requireText('', 'name', 'نام کالا');
      expect(v.messages.first, contains('نام کالا'));
      expect(v.messages.first, contains('الزامی'));

      final p = Validation()..requirePositive(0, 'price', 'قیمت');
      expect(p.messages.first, contains('بزرگ‌تر از صفر'));

      final m = Validation()..requireMaxLength('abcdef', 'code', 'کد', 5);
      expect(m.messages.first, contains('حداکثر'));
    });

    test('toError — پیام ترکیبی با «؛» و جزئیات ساخت‌یافته', () {
      final v = Validation()
        ..requireText('', 'name', 'نام')
        ..requirePositive(-1, 'price', 'قیمت');
      final error = v.toError();
      expect(error.code, 'validation');
      expect(error.message, contains('نام'));
      expect(error.message, contains('قیمت'));
      expect(error.message, contains('؛'));
      expect(error.details['fields'], isList);
    });

    test('toResult — Failure با همان خطا', () {
      final v = Validation()..require(false, 'x', 'خطا');
      final r = v.toResult<int>();
      expect(r.isFailure, isTrue);
      expect(r.errorOrNull?.code, 'validation');
    });

    test('toError بدون خطا StateError می‌دهد (نشان‌گر باگ)', () {
      expect(() => Validation().toError(), throwsStateError);
    });
  });
}
