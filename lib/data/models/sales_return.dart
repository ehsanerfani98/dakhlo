class SalesReturnItem {
  final int? id;
  final int? returnId;
  final int invoiceItemId; // ردیف اصلی فاکتور که برگشت شده
  final int productId;
  final String productName;
  final String variant;
  final int quantity;
  final int unitSellPrice;

  const SalesReturnItem({
    this.id,
    this.returnId,
    required this.invoiceItemId,
    required this.productId,
    required this.productName,
    this.variant = '',
    required this.quantity,
    required this.unitSellPrice,
  });

  int get lineRefund => quantity * unitSellPrice;

  String get displayTitle =>
      variant.trim().isEmpty ? productName : '$productName ($variant)';

  SalesReturnItem copyWith({int? id, int? returnId}) => SalesReturnItem(
        id: id ?? this.id,
        returnId: returnId ?? this.returnId,
        invoiceItemId: invoiceItemId,
        productId: productId,
        productName: productName,
        variant: variant,
        quantity: quantity,
        unitSellPrice: unitSellPrice,
      );

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'return_id': returnId,
        'invoice_item_id': invoiceItemId,
        'product_id': productId,
        'product_name': productName,
        'variant': variant,
        'quantity': quantity,
        'unit_sell_price': unitSellPrice,
      };

  factory SalesReturnItem.fromMap(Map<String, dynamic> map) => SalesReturnItem(
        id: map['id'] as int?,
        returnId: map['return_id'] as int?,
        invoiceItemId: (map['invoice_item_id'] ?? 0) as int,
        productId: (map['product_id'] ?? 0) as int,
        productName: (map['product_name'] ?? '') as String,
        variant: (map['variant'] ?? '') as String,
        quantity: (map['quantity'] ?? 1) as int,
        unitSellPrice: (map['unit_sell_price'] ?? 0) as int,
      );
}

class SalesReturn {
  final int? id;
  final int invoiceId;
  final String invoiceNumber;
  final int? customerId;
  final String customerName;
  final int refundTotal;
  final String reason;
  final int date;
  final int createdAt;
  final List<SalesReturnItem> items;

  const SalesReturn({
    this.id,
    required this.invoiceId,
    this.invoiceNumber = '',
    this.customerId,
    this.customerName = '',
    required this.refundTotal,
    this.reason = '',
    required this.date,
    required this.createdAt,
    this.items = const [],
  });

  DateTime get returnDate => DateTime.fromMillisecondsSinceEpoch(date);

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'invoice_id': invoiceId,
        'invoice_number': invoiceNumber,
        'customer_id': customerId,
        'customer_name': customerName,
        'refund_total': refundTotal,
        'reason': reason,
        'date': date,
        'created_at': createdAt,
      };

  factory SalesReturn.fromMap(
    Map<String, dynamic> map, {
    List<SalesReturnItem> items = const [],
  }) =>
      SalesReturn(
        id: map['id'] as int?,
        invoiceId: (map['invoice_id'] ?? 0) as int,
        invoiceNumber: (map['invoice_number'] ?? '') as String,
        customerId: map['customer_id'] as int?,
        customerName: (map['customer_name'] ?? '') as String,
        refundTotal: (map['refund_total'] ?? 0) as int,
        reason: (map['reason'] ?? '') as String,
        date: (map['date'] ?? map['created_at'] ??
                DateTime.now().millisecondsSinceEpoch) as int,
        createdAt:
            (map['created_at'] ?? DateTime.now().millisecondsSinceEpoch) as int,
        items: items,
      );
}
