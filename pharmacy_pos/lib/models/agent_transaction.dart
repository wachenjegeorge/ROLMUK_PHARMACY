class AgentTransaction {
  final int id;
  final String provider;       // 'MPESA' or 'KCB'
  final String transactionType; // 'DEPOSIT', 'WITHDRAWAL', 'TRANSFER'
  final double amount;
  final String? customerPhone;
  final String? reference;
  final String status;
  final int userId;
  final DateTime createdAt;

  AgentTransaction({
    required this.id,
    required this.provider,
    required this.transactionType,
    required this.amount,
    this.customerPhone,
    this.reference,
    required this.status,
    required this.userId,
    required this.createdAt,
  });

  factory AgentTransaction.fromJson(Map<String, dynamic> json) {
    return AgentTransaction(
      id: json['id'],
      provider: json['provider'],
      transactionType: json['transaction_type'],
      amount: (json['amount'] as num).toDouble(),
      customerPhone: json['customer_phone'],
      reference: json['reference'],
      status: json['status'] ?? 'COMPLETED',
      userId: json['user_id'],
      createdAt: DateTime.parse(json['created_at']),
    );
  }
}