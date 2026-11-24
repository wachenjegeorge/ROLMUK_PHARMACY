class ReturnRefundItem {
  final int id;
  final int productId;
  final int quantity;
  final double refundAmount;

  ReturnRefundItem({
    required this.id,
    required this.productId,
    required this.quantity,
    required this.refundAmount,
  });

  factory ReturnRefundItem.fromJson(Map<String, dynamic> json) {
    return ReturnRefundItem(
      id: json['id'],
      productId: json['product_id'],
      quantity: json['quantity'],
      refundAmount: (json['refund_amount'] as num).toDouble(),
    );
  }
}

class ReturnRefund {
  final int id;
  final int originalSaleId;
  final int userId;
  final DateTime returnDate;
  final double totalRefund;
  final String? reason;
  final String status;
  final List<ReturnRefundItem> items;

  ReturnRefund({
    required this.id,
    required this.originalSaleId,
    required this.userId,
    required this.returnDate,
    required this.totalRefund,
    this.reason,
    required this.status,
    required this.items,
  });

  factory ReturnRefund.fromJson(Map<String, dynamic> json) {
    final items = (json['items'] as List? ?? [])
        .map((e) => ReturnRefundItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return ReturnRefund(
      id: json['id'],
      originalSaleId: json['original_sale_id'],
      userId: json['user_id'],
      returnDate: DateTime.parse(json['return_date']),
      totalRefund: (json['total_refund'] as num).toDouble(),
      reason: json['reason'],
      status: json['status'],
      items: items,
    );
  }
}