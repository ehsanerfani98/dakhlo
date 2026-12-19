class Product {
  final int? id;
  final String name;
  final String sku; // کد فنی (لوازم یدکی) یا بارکد
  final String variant; // سایز/رنگ (پوشاک) یا مدل خودرو
  final String category;
  final int buyPrice;
  final int sellPrice;
  final int stock;
  final int minStock;
  final String imagePath; // مسیر تصویر انتخابی محصول
  final int createdAt;

  const Product({
    this.id,
    required this.name,
    this.sku = '',
    this.variant = '',
    this.category = 'عمومی',
    required this.buyPrice,
    required this.sellPrice,
    required this.stock,
    this.minStock = 3,
    this.imagePath = '',
    required this.createdAt,
  });

  int get unitProfit => sellPrice - buyPrice;
  bool get isLowStock => stock <= minStock;
  bool get isOutOfStock => stock <= 0;

  String get displayTitle => variant.trim().isEmpty ? name : '$name ($variant)';

  Product copyWith({
    int? id,
    String? name,
    String? sku,
    String? variant,
    String? category,
    int? buyPrice,
    int? sellPrice,
    int? stock,
    int? minStock,
    String? imagePath,
    int? createdAt,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      sku: sku ?? this.sku,
      variant: variant ?? this.variant,
      category: category ?? this.category,
      buyPrice: buyPrice ?? this.buyPrice,
      sellPrice: sellPrice ?? this.sellPrice,
      stock: stock ?? this.stock,
      minStock: minStock ?? this.minStock,
      imagePath: imagePath ?? this.imagePath,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'sku': sku,
        'variant': variant,
        'category': category,
        'buy_price': buyPrice,
        'sell_price': sellPrice,
        'stock': stock,
        'min_stock': minStock,
        'image_path': imagePath,
        'created_at': createdAt,
      };

  factory Product.fromMap(Map<String, dynamic> map) => Product(
        id: map['id'] as int?,
        name: (map['name'] ?? '') as String,
        sku: (map['sku'] ?? '') as String,
        variant: (map['variant'] ?? '') as String,
        category: (map['category'] ?? 'عمومی') as String,
        buyPrice: (map['buy_price'] ?? 0) as int,
        sellPrice: (map['sell_price'] ?? 0) as int,
        stock: (map['stock'] ?? 0) as int,
        minStock: (map['min_stock'] ?? 3) as int,
        imagePath: (map['image_path'] ?? '') as String,
        createdAt: (map['created_at'] ?? DateTime.now().millisecondsSinceEpoch) as int,
      );
}
