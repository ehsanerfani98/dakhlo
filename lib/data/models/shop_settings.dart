enum BusinessType {
  clothing('پوشاک و کیف‌وکفش', 'سایز / رنگ (مثلاً مشکی - L)'),
  autoParts('لوازم یدکی', 'مدل خودرو (مثلاً پژو ۲۰۶)'),
  onlineShop('آنلاین‌شاپ', 'مدل / رنگ / بسته'),
  general('فروشگاه عمومی', 'توضیح یا تنوع کالا');

  final String label;
  final String variantHint;
  const BusinessType(this.label, this.variantHint);

  static BusinessType fromName(String? value) {
    return BusinessType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => BusinessType.general,
    );
  }
}

class ShopSettings {
  final String shopName;
  final String phone;
  final String cardNumber;
  final String currency;
  final BusinessType businessType;

  const ShopSettings({
    this.shopName = 'فروشگاه من',
    this.phone = '',
    this.cardNumber = '',
    this.currency = 'تومان',
    this.businessType = BusinessType.general,
  });

  ShopSettings copyWith({
    String? shopName,
    String? phone,
    String? cardNumber,
    String? currency,
    BusinessType? businessType,
  }) {
    return ShopSettings(
      shopName: shopName ?? this.shopName,
      phone: phone ?? this.phone,
      cardNumber: cardNumber ?? this.cardNumber,
      currency: currency ?? this.currency,
      businessType: businessType ?? this.businessType,
    );
  }
}
