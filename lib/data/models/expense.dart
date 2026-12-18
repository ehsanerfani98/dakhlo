enum ExpenseCategory {
  shipping('پست و پیک'),
  rent('اجاره مغازه'),
  ads('تبلیغات و اینستاگرام'),
  utilities('آب، برق و اینترنت'),
  purchase('خرید ملزومات'),
  other('سایر هزینه‌ها');

  final String label;
  const ExpenseCategory(this.label);

  static ExpenseCategory fromName(String? value) {
    return ExpenseCategory.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ExpenseCategory.other,
    );
  }
}

class Expense {
  final int? id;
  final String title;
  final ExpenseCategory category;
  final int amount;
  final String note;
  final int createdAt;

  const Expense({
    this.id,
    required this.title,
    required this.category,
    required this.amount,
    this.note = '',
    required this.createdAt,
  });

  DateTime get createdDate => DateTime.fromMillisecondsSinceEpoch(createdAt);

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'category': category.name,
        'amount': amount,
        'note': note,
        'created_at': createdAt,
      };

  factory Expense.fromMap(Map<String, dynamic> map) => Expense(
        id: map['id'] as int?,
        title: (map['title'] ?? '') as String,
        category: ExpenseCategory.fromName(map['category'] as String?),
        amount: (map['amount'] ?? 0) as int,
        note: (map['note'] ?? '') as String,
        createdAt:
            (map['created_at'] ?? DateTime.now().millisecondsSinceEpoch) as int,
      );
}
