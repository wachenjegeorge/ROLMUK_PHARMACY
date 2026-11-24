class Expense {
  final int id;
  final int userId;
  final String? userName;
  final int? shiftId;
  final String category;
  final String? description;
  final double amount;
  final String paymentMethod;
  final String? reference;
  final DateTime expenseDate;
  final DateTime createdAt;

  Expense({
    required this.id,
    required this.userId,
    this.userName,
    this.shiftId,
    required this.category,
    this.description,
    required this.amount,
    required this.paymentMethod,
    this.reference,
    required this.expenseDate,
    required this.createdAt,
  });

  factory Expense.fromJson(Map<String, dynamic> json) {
    return Expense(
      id: json['id'],
      userId: json['user_id'],
      userName: json['user_name'],
      shiftId: json['shift_id'],
      category: json['category'] ?? 'Other',
      description: json['description'],
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      paymentMethod: json['payment_method'] ?? 'Cash',
      reference: json['reference'],
      expenseDate: DateTime.parse(json['expense_date']),
      createdAt: DateTime.parse(json['created_at']),
    );
  }
}