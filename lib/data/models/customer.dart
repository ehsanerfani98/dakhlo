class Customer {
  final int? id;
  final String name;
  final String phone;
  final String note; // آیدی اینستاگرام، آدرس یا یادداشت
  final int debt; // مانده بدهی (نسیه)
  final int createdAt;

  const Customer({
    this.id,
    required this.name,
    this.phone = '',
    this.note = '',
    this.debt = 0,
    required this.createdAt,
  });

  Customer copyWith({
    int? id,
    String? name,
    String? phone,
    String? note,
    int? debt,
    int? createdAt,
  }) {
    return Customer(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      note: note ?? this.note,
      debt: debt ?? this.debt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'phone': phone,
        'note': note,
        'debt': debt,
        'created_at': createdAt,
      };

  factory Customer.fromMap(Map<String, dynamic> map) => Customer(
        id: map['id'] as int?,
        name: (map['name'] ?? '') as String,
        phone: (map['phone'] ?? '') as String,
        note: (map['note'] ?? '') as String,
        debt: (map['debt'] ?? 0) as int,
        createdAt: (map['created_at'] ?? DateTime.now().millisecondsSinceEpoch) as int,
      );
}
