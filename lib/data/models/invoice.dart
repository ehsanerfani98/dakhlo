enum PaymentMethod {
  pos('کارت‌خوان'),
  card('کارت‌به‌کارت'),
  cash('نقدی'),
  credit('نسیه');

  final String label;
  const PaymentMethod(this.label);

  static PaymentMethod fromName(String? value) {
    return PaymentMethod.values.firstWhere(
      (e) => e.name == value,
      orElse: () => PaymentMethod.pos,
    );
  }
}

enum ShippingStatus {
  none('حضوری'),
  pending('آماده ارسال'),
  shipped('ارسال شده'),
  delivered('تحویل شده');

  final String label;
  const ShippingStatus(this.label);

  static ShippingStatus fromName(String? value) {
    return ShippingStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ShippingStatus.none,
    );
  }
}

class InvoiceItem {
  final int? id;
  final int? invoiceId;
  final int productId;
  final String productName;
  final String variant;
  final int quantity;
  final int unitBuyPrice;
  final int unitSellPrice;

  const InvoiceItem({
    this.id,
    this.invoiceId,
    required this.productId,
    required this.productName,
    this.variant = '',
    required this.quantity,
    required this.unitBuyPrice,
    required this.unitSellPrice,
  });

  int get lineTotal => quantity * unitSellPrice;
  int get lineProfit => quantity * (unitSellPrice - unitBuyPrice);

  String get displayTitle =>
      variant.trim().isEmpty ? productName : '$productName ($variant)';

  InvoiceItem copyWith({int? quantity, int? invoiceId}) => InvoiceItem(
        id: id,
        invoiceId: invoiceId ?? this.invoiceId,
        productId: productId,
        productName: productName,
        variant: variant,
        quantity: quantity ?? this.quantity,
        unitBuyPrice: unitBuyPrice,
        unitSellPrice: unitSellPrice,
      );

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'invoice_id': invoiceId,
        'product_id': productId,
        'product_name': productName,
        'variant': variant,
        'quantity': quantity,
        'unit_buy_price': unitBuyPrice,
        'unit_sell_price': unitSellPrice,
      };

  factory InvoiceItem.fromMap(Map<String, dynamic> map) => InvoiceItem(
        id: map['id'] as int?,
        invoiceId: map['invoice_id'] as int?,
        productId: (map['product_id'] ?? 0) as int,
        productName: (map['product_name'] ?? '') as String,
        variant: (map['variant'] ?? '') as String,
        quantity: (map['quantity'] ?? 1) as int,
        unitBuyPrice: (map['unit_buy_price'] ?? 0) as int,
        unitSellPrice: (map['unit_sell_price'] ?? 0) as int,
      );
}

class Invoice {
  final int? id;
  final String invoiceNumber;
  final int? customerId;
  final String customerName;
  final int subtotal;
  final int discount;
  final int shippingCost;
  final int total;
  final int totalProfit;
  final PaymentMethod paymentMethod;
  final int paidAmount;
  final ShippingStatus shippingStatus;
  final String trackingCode;
  final String note;
  final int createdAt;
  final List<InvoiceItem> items;

  const Invoice({
    this.id,
    required this.invoiceNumber,
    this.customerId,
    required this.customerName,
    required this.subtotal,
    this.discount = 0,
    this.shippingCost = 0,
    required this.total,
    required this.totalProfit,
    required this.paymentMethod,
    required this.paidAmount,
    this.shippingStatus = ShippingStatus.none,
    this.trackingCode = '',
    this.note = '',
    required this.createdAt,
    this.items = const [],
  });

  int get remainingDebt => (total - paidAmount).clamp(0, total);
  DateTime get createdDate => DateTime.fromMillisecondsSinceEpoch(createdAt);

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'invoice_number': invoiceNumber,
        'customer_id': customerId,
        'customer_name': customerName,
        'subtotal': subtotal,
        'discount': discount,
        'shipping_cost': shippingCost,
        'total': total,
        'total_profit': totalProfit,
        'payment_method': paymentMethod.name,
        'paid_amount': paidAmount,
        'shipping_status': shippingStatus.name,
        'tracking_code': trackingCode,
        'note': note,
        'created_at': createdAt,
      };

  factory Invoice.fromMap(
    Map<String, dynamic> map, {
    List<InvoiceItem> items = const [],
  }) =>
      Invoice(
        id: map['id'] as int?,
        invoiceNumber: (map['invoice_number'] ?? '') as String,
        customerId: map['customer_id'] as int?,
        customerName: (map['customer_name'] ?? 'مشتری حضوری') as String,
        subtotal: (map['subtotal'] ?? 0) as int,
        discount: (map['discount'] ?? 0) as int,
        shippingCost: (map['shipping_cost'] ?? 0) as int,
        total: (map['total'] ?? 0) as int,
        totalProfit: (map['total_profit'] ?? 0) as int,
        paymentMethod: PaymentMethod.fromName(map['payment_method'] as String?),
        paidAmount: (map['paid_amount'] ?? 0) as int,
        shippingStatus:
            ShippingStatus.fromName(map['shipping_status'] as String?),
        trackingCode: (map['tracking_code'] ?? '') as String,
        note: (map['note'] ?? '') as String,
        createdAt:
            (map['created_at'] ?? DateTime.now().millisecondsSinceEpoch) as int,
        items: items,
      );
}
