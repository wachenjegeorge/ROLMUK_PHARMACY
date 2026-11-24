class PurchaseOrderItem {
  final int id;
  final int productId;
  final int quantity;
  final double buyingPrice;
  final double? sellingPrice;
  final int receivedQuantity;
  final String? batchNumber;
  final DateTime? expiryDate;

  PurchaseOrderItem({
    required this.id,
    required this.productId,
    required this.quantity,
    required this.buyingPrice,
    this.sellingPrice,
    required this.receivedQuantity,
    this.batchNumber,
    this.expiryDate,
  });

  factory PurchaseOrderItem.fromJson(Map<String, dynamic> json) {
    return PurchaseOrderItem(
      id: json['id'],
      productId: json['product_id'],
      quantity: json['quantity'],
      buyingPrice: (json['buying_price'] as num).toDouble(),
      sellingPrice: (json['selling_price'] as num?)?.toDouble(),
      receivedQuantity: json['received_quantity'] ?? 0,
      batchNumber: json['batch_number'],
      expiryDate: json['expiry_date'] != null ? DateTime.parse(json['expiry_date']) : null,
    );
  }
}

class PurchaseOrder {
  final int id;
  final int supplierId;
  final int userId;
  final DateTime orderDate;
  final String status;
  final double totalAmount;
  final String? note;
  final List<PurchaseOrderItem> items;

  PurchaseOrder({
    required this.id,
    required this.supplierId,
    required this.userId,
    required this.orderDate,
    required this.status,
    required this.totalAmount,
    this.note,
    required this.items,
  });

  factory PurchaseOrder.fromJson(Map<String, dynamic> json) {
    final items = (json['items'] as List? ?? [])
        .map((e) => PurchaseOrderItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return PurchaseOrder(
      id: json['id'],
      supplierId: json['supplier_id'],
      userId: json['user_id'],
      orderDate: DateTime.parse(json['order_date']),
      status: json['status'],
      totalAmount: (json['total_amount'] as num).toDouble(),
      note: json['note'],
      items: items,
    );
  }
}