class PurchaseItem {
  final int? id;
  final int? purchaseId;
  final int productId;
  final String productName;
  final String variant;
  final int quantity;
  final int unitCost; // بهای تمام‌شده هر واحد در لحظه خرید

  const PurchaseItem({
    this.id,
    this.purchaseId,
    required this.productId,
    required this.productName,
    this.variant = '',
    required this.quantity,
    required this.unitCost,
  });

  int get lineCost => quantity * unitCost;

  String get displayTitle =>
      variant.trim().isEmpty ? productName : '$productName ($variant)';

  PurchaseItem copyWith({
    int? id,
    int? purchaseId,
    int? quantity,
    int? unitCost,
  }) =>
      PurchaseItem(
        id: id ?? this.id,
        purchaseId: purchaseId ?? this.purchaseId,
        productId: productId,
        productName: productName,
        variant: variant,
        quantity: quantity ?? this.quantity,
        unitCost: unitCost ?? this.unitCost,
      );

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'purchase_id': purchaseId,
        'product_id': productId,
        'product_name': productName,
        'variant': variant,
        'quantity': quantity,
        'unit_cost': unitCost,
      };

  factory PurchaseItem.fromMap(Map<String, dynamic> map) => PurchaseItem(
        id: map['id'] as int?,
        purchaseId: map['purchase_id'] as int?,
        productId: (map['product_id'] ?? 0) as int,
        productName: (map['product_name'] ?? '') as String,
        variant: (map['variant'] ?? '') as String,
        quantity: (map['quantity'] ?? 1) as int,
        unitCost: (map['unit_cost'] ?? 0) as int,
      );
}

class Purchase {
  final int? id;
  final String supplierName;
  final int total;
  final String note;
  final int date; // تاریخ خرید (قابل انتخاب با دیت‌پیکر شمسی)
  final int createdAt;
  final List<PurchaseItem> items;

  const Purchase({
    this.id,
    this.supplierName = '',
    required this.total,
    this.note = '',
    required this.date,
    required this.createdAt,
    this.items = const [],
  });

  DateTime get purchaseDate => DateTime.fromMillisecondsSinceEpoch(date);
  int get itemsCount => items.fold(0, (s, i) => s + i.quantity);

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'supplier_name': supplierName,
        'total': total,
        'note': note,
        'date': date,
        'created_at': createdAt,
      };

  factory Purchase.fromMap(
    Map<String, dynamic> map, {
    List<PurchaseItem> items = const [],
  }) =>
      Purchase(
        id: map['id'] as int?,
        supplierName: (map['supplier_name'] ?? '') as String,
        total: (map['total'] ?? 0) as int,
        note: (map['note'] ?? '') as String,
        date: (map['date'] ?? map['created_at'] ??
                DateTime.now().millisecondsSinceEpoch) as int,
        createdAt:
            (map['created_at'] ?? DateTime.now().millisecondsSinceEpoch) as int,
        items: items,
      );
}
