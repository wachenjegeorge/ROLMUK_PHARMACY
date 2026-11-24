class StockTakeItem {
  final int id;
  final int productId;
  final int batchId;
  final String? productName;
  final String? productCode;
  final String? batchNumber;
  final DateTime? expiryDate;
  final double buyingPrice;
  final int expectedQty;
  final int? countedQty;
  final int? variance;
  final double? varianceValue;
  final String? notes;

  StockTakeItem({
    required this.id,
    required this.productId,
    required this.batchId,
    this.productName,
    this.productCode,
    this.batchNumber,
    this.expiryDate,
    required this.buyingPrice,
    required this.expectedQty,
    this.countedQty,
    this.variance,
    this.varianceValue,
    this.notes,
  });

  factory StockTakeItem.fromJson(Map<String, dynamic> json) {
    return StockTakeItem(
      id: json['id'],
      productId: json['product_id'],
      batchId: json['batch_id'],
      productName: json['product_name'],
      productCode: json['product_code'],
      batchNumber: json['batch_number'],
      expiryDate: json['expiry_date'] != null
          ? DateTime.tryParse(json['expiry_date'])
          : null,
      buyingPrice: (json['buying_price'] as num?)?.toDouble() ?? 0,
      expectedQty: (json['expected_qty'] as num?)?.toInt() ?? 0,
      countedQty: json['counted_qty'],
      variance: json['variance'],
      varianceValue: (json['variance_value'] as num?)?.toDouble(),
      notes: json['notes'],
    );
  }
}

class StockTake {
  final int id;
  final int userId;
  final String? userName;
  final DateTime startedAt;
  final DateTime? completedAt;
  final DateTime? appliedAt;
  final String status;
  final String? categoryFilter;
  final String? supplierFilter;
  final String? notes;
  final int totalItems;
  final int totalExpectedUnits;
  final int totalCountedUnits;
  final int totalVarianceUnits;
  final double totalVarianceValue;
  final List<StockTakeItem> items;

  StockTake({
    required this.id,
    required this.userId,
    this.userName,
    required this.startedAt,
    this.completedAt,
    this.appliedAt,
    required this.status,
    this.categoryFilter,
    this.supplierFilter,
    this.notes,
    required this.totalItems,
    required this.totalExpectedUnits,
    required this.totalCountedUnits,
    required this.totalVarianceUnits,
    required this.totalVarianceValue,
    this.items = const [],
  });

  factory StockTake.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List?) ?? [];
    return StockTake(
      id: json['id'],
      userId: json['user_id'],
      userName: json['user_name'],
      startedAt: DateTime.parse(json['started_at']),
      completedAt: json['completed_at'] != null
          ? DateTime.tryParse(json['completed_at'])
          : null,
      appliedAt: json['applied_at'] != null
          ? DateTime.tryParse(json['applied_at'])
          : null,
      status: json['status'] ?? 'DRAFT',
      categoryFilter: json['category_filter'],
      supplierFilter: json['supplier_filter'],
      notes: json['notes'],
      totalItems: (json['total_items'] as num?)?.toInt() ?? 0,
      totalExpectedUnits: (json['total_expected_units'] as num?)?.toInt() ?? 0,
      totalCountedUnits: (json['total_counted_units'] as num?)?.toInt() ?? 0,
      totalVarianceUnits: (json['total_variance_units'] as num?)?.toInt() ?? 0,
      totalVarianceValue:
          (json['total_variance_value'] as num?)?.toDouble() ?? 0,
      items: rawItems
          .map((e) => StockTakeItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}