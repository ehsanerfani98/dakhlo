// Result/AppError — مدیریت خطا با پیام فارسی (تسک T14)
// طبق docs/ARCHITECTURE_DESIGN.md §۳ (core/result) و §۱۱ استاندارد کدنویسی:
// «نام‌گذاری انگلیسی، متن‌های کاربر فارسی» — هر خطای دامنه یک پیام فارسی
// روشن برای کاربر دارد و کد ماشینی پایدار برای تست/گزارش.
//
// الگوی مصرف:
// * سرویس‌ها Result<T> برمی‌گردانند (بدون exception برای حالت‌های مورد انتظار).
// * داخل تراکنش‌های drift خطا با AppException پرتاب می‌شود تا Rollback کامل
//   انجام شود؛ لایه بالاتر آن را به Result.failure تبدیل می‌کند.
// * این فایل خالص است — بدون Flutter.
library;

/// خطای دامنه — کد ماشینی پایدار + پیام فارسی برای کاربر.
class AppError {
  const AppError._(this.code, this.message, [this.details = const {}]);

  /// کد ماشینی پایدار (برای تست/گزارش/لاگ) — مثلاً validation، not_found.
  final String code;

  /// پیام فارسی روشن — مستقیم نمایش‌پذیر به کاربر.
  final String message;

  /// جزئیات ساخت‌یافته برای لاگ/تست (هرگز مستقیم نمایش داده نمی‌شود).
  final Map<String, Object?> details;

  // ---------- کارخانه‌های رایج دامنه ----------

  factory AppError.validation(String message,
          {Map<String, Object?> details = const {}}) =>
      AppError._('validation', message, details);

  factory AppError.notFound(String entityFa, Object? id) => AppError._(
        'not_found',
        id == null ? '$entityFa یافت نشد' : '$entityFa با شناسه «$id» یافت نشد',
        {'entity': entityFa, 'id': id},
      );

  factory AppError.duplicate(String entityFa, String keyDesc) => AppError._(
        'duplicate',
        '$entityFa با مشخصات «$keyDesc» از قبل وجود دارد',
        {'entity': entityFa},
      );

  factory AppError.insufficientStock(
    String productFa, {
    required double available,
    required double requested,
  }) =>
      AppError._(
        'insufficient_stock',
        'موجودی «$productFa» کافی نیست — موجودی فعلی: $available، درخواست: $requested',
        {'product': productFa, 'available': available, 'requested': requested},
      );

  factory AppError.unbalancedVoucher(
    Object voucherRef, {
    required int debit,
    required int credit,
  }) =>
      AppError._(
        'unbalanced_voucher',
        'سند «$voucherRef» متوازن نیست — بدهکار: $debit، بستانکار: $credit',
        {'debit': debit, 'credit': credit},
      );

  factory AppError.unauthorized(String actionFa) => AppError._(
        'unauthorized',
        'برای «$actionFa» مجوز ندارید',
        {'action': actionFa},
      );

  /// ورود ناموفق — پیام عمومی برای افشا نکردن وجود/عدم وجود کاربر (T15).
  factory AppError.invalidCredentials() => const AppError._(
        'invalid_credentials',
        'نام کاربری یا رمز عبور نادرست است',
      );

  /// حساب کاربر غیرفعال است (T15).
  factory AppError.userInactive() => const AppError._(
        'user_inactive',
        'حساب کاربری غیرفعال است؛ با مدیر سیستم تماس بگیرید',
      );

  factory AppError.fiscalClosed() => const AppError._(
        'fiscal_closed',
        'سال مالی بسته است؛ ثبت یا اصلاح سند در آن ممکن نیست',
      );

  factory AppError.invalidState(String message) =>
      AppError._('invalid_state', message);

  factory AppError.unexpected(Object error, {String? context}) => AppError._(
        'unexpected',
        'خطای غیرمنتظره'
            '${context == null ? '' : ' در $context'} — لطفاً با پشتیبانی تماس بگیرید',
        {'error': error.toString()},
      );

  @override
  String toString() => 'خطا [$code]: $message';

  @override
  bool operator ==(Object other) =>
      other is AppError && other.code == code && other.message == message;

  @override
  int get hashCode => Object.hash(code, message);
}

/// استثنای دامنه — فقط برای شکستن تراکنش‌ها (Rollback اتمی) و مرزهای
/// فنی؛ پیام همان پیام فارسی AppError است.
class AppException implements Exception {
  AppException(this.error);

  final AppError error;

  @override
  String toString() => error.toString();
}

/// نتیجه عملیات — Success یا Failure (sealed برای exhaustive-switch).
sealed class Result<T> {
  const Result();

  const factory Result.success(T value) = Success<T>;

  const factory Result.failure(AppError error) = Failure<T>;

  bool get isSuccess => this is Success<T>;
  bool get isFailure => this is Failure<T>;

  T? get valueOrNull => switch (this) {
        Success<T>(:final value) => value,
        Failure<T>() => null,
      };

  AppError? get errorOrNull => switch (this) {
        Success<T>() => null,
        Failure<T>(:final error) => error,
      };

  R fold<R>(
    R Function(T value) onSuccess,
    R Function(AppError error) onFailure,
  ) =>
      switch (this) {
        Success<T>(:final value) => onSuccess(value),
        Failure<T>(:final error) => onFailure(error),
      };

  Result<R> map<R>(R Function(T value) transform) => switch (this) {
        Success<T>(:final value) => Result.success(transform(value)),
        Failure<T>(:final error) => Result.failure(error),
      };

  Result<R> flatMap<R>(Result<R> Function(T value) transform) => switch (this) {
        Success<T>(:final value) => transform(value),
        Failure<T>(:final error) => Result.failure(error),
      };

  Result<T> onSuccess(void Function(T value) action) {
    final v = valueOrNull;
    if (v != null) action(v);
    return this;
  }

  Result<T> onFailure(void Function(AppError error) action) {
    final e = errorOrNull;
    if (e != null) action(e);
    return this;
  }

  /// مقدار یا جایگزین محاسبه‌شده از خطا.
  T getOrElse(T Function(AppError error) orElse) => switch (this) {
        Success<T>(:final value) => value,
        Failure<T>(:final error) => orElse(error),
      };

  /// مقدار یا پرتاب AppException (برای جاهایی که شکست یعنی باگ).
  T getOrThrow() => switch (this) {
        Success<T>(:final value) => value,
        Failure<T>(:final error) => throw AppException(error),
      };
}

class Success<T> extends Result<T> {
  const Success(this.value);

  final T value;

  @override
  String toString() => 'Success($value)';
}

class Failure<T> extends Result<T> {
  const Failure(this.error);

  final AppError error;

  @override
  String toString() => 'Failure($error)';
}

/// اجرای محافظت‌شده هم‌زمان — هر استثنا/خطا به Result.failure تبدیل
/// می‌شود. AppException (خطای دامنه) دست‌نخورده به خطای خودش نگه داشته
/// می‌شود؛ Error های موتور (مثل StateError) هم برای مرز سرویس به خطای
/// غیرمنتظره تبدیل می‌شوند تا به کاربر پیام فارسی برسد.
Result<T> tryRun<T>(T Function() body, {String? context}) {
  try {
    return Result.success(body());
  } on AppException catch (e) {
    return Result.failure(e.error);
  } on Exception catch (e) {
    return Result.failure(AppError.unexpected(e, context: context));
  } on Error catch (e) {
    return Result.failure(AppError.unexpected(e, context: context));
  }
}

/// نسخه ناهم‌زمان tryRun — برای سرویس‌های async.
Future<Result<T>> tryRunAsync<T>(Future<T> Function() body,
    {String? context}) async {
  try {
    return Result.success(await body());
  } on AppException catch (e) {
    return Result.failure(e.error);
  } on Exception catch (e) {
    return Result.failure(AppError.unexpected(e, context: context));
  } on Error catch (e) {
    return Result.failure(AppError.unexpected(e, context: context));
  }
}

/// خطای اعتبارسنجی یک فیلد.
class FieldError {
  const FieldError(this.field, this.messageFa);

  /// نام فنی فیلد (برای لاگ/تست) — مثلاً credit_limit.
  final String field;

  /// پیام فارسی برای نمایش زیر فیلد.
  final String messageFa;

  @override
  String toString() => '$field: $messageFa';
}

/// گردآورنده خطاهای اعتبارسنجی — همه خطاها یکجا به کاربر نشان داده
/// می‌شود (نه خطا به خطا).
class Validation {
  final List<FieldError> _errors = [];

  /// تعداد خطاهای ثبت‌شده.
  int get count => _errors.length;

  bool get hasErrors => _errors.isNotEmpty;

  List<FieldError> get errors => List.unmodifiable(_errors);

  /// فقط متن پیام‌های فارسی.
  List<String> get messages => _errors.map((e) => e.messageFa).toList();

  /// افزودن خطا در صورت برقرار نبودن شرط.
  void require(bool condition, String field, String messageFa) {
    if (!condition) _errors.add(FieldError(field, messageFa));
  }

  /// متن ضروری — خالی/فقط فاصله مجاز نیست.
  void requireText(String? value, String field, String labelFa) {
    if (value == null || value.trim().isEmpty) {
      _errors.add(FieldError(field, '«$labelFa» الزامی است'));
    }
  }

  /// عدد صحیح مثبت (اکیداً > ۰) — مثل مبالغ و نرخ‌ها.
  void requirePositive(int value, String field, String labelFa) {
    if (value <= 0) {
      _errors.add(FieldError(field, '«$labelFa» باید بزرگ‌تر از صفر باشد'));
    }
  }

  /// عدد صحیح نامنفی (≥ ۰).
  void requireNonNegative(int value, String field, String labelFa) {
    if (value < 0) {
      _errors.add(FieldError(field, '«$labelFa» نمی‌تواند منفی باشد'));
    }
  }

  /// حداکثر طول متن.
  void requireMaxLength(String? value, String field, String labelFa, int max) {
    if (value != null && value.length > max) {
      _errors.add(FieldError(field, '«$labelFa» حداکثر $max نویسه است'));
    }
  }

  /// تبدیل به AppError — پیام ترکیبی فارسی با جداکننده «؛».
  AppError toError() {
    if (_errors.isEmpty) {
      throw StateError('بدون خطای اعتبارسنجی');
    }
    return AppError.validation(
      'اعتبارسنجی ناموفق: ${_errors.map((e) => e.messageFa).join('؛ ')}',
      details: {
        'fields': _errors
            .map((e) => {'field': e.field, 'message': e.messageFa})
            .toList(),
      },
    );
  }

  /// تبدیل به Result شکست‌خورده.
  Result<T> toResult<T>() => Result.failure(toError());
}
