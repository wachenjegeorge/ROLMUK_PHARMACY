class ProductBatch {
  final int id;
  final int productId;
  final String batchNumber;
  final int quantity;
  final DateTime expiryDate;
  final double? buyingPrice;
  final double? sellingPrice;
  final String? supplier;   // <-- NEW FIELD
  final DateTime createdAt;

  ProductBatch({
    required this.id,
    required this.productId,
    required this.batchNumber,
    required this.quantity,
    required this.expiryDate,
    this.buyingPrice,
    this.sellingPrice,
    this.supplier,          // <-- NEW PARAM
    required this.createdAt,
  });

  factory ProductBatch.fromJson(Map<String, dynamic> json) {
    return ProductBatch(
      id: json['id'],
      productId: json['product_id'],
      batchNumber: json['batch_number'],
      quantity: json['quantity'],
      expiryDate: DateTime.parse(json['expiry_date']),
      buyingPrice: (json['buying_price'] as num?)?.toDouble(),
      sellingPrice: (json['selling_price'] as num?)?.toDouble(),
      supplier: json['supplier'],   // <-- NEW MAPPING
      createdAt: DateTime.parse(json['created_at']),
    );
  }
}