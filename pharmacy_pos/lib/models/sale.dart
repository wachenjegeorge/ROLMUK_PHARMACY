class SaleItem {
  final int? id;
  final int productId;
  final String? productName;    // NEW: for display
  final int quantity;
  final double price;
  final double buyingPrice;
  final double vat;
  final bool controlled;
  final String? customerName;
  final String? customerCode;
  final String? prescriptionFile;
  final int? batchId;           // NEW: FEFO
  final String? batchNumber;    // NEW: FEFO
  final DateTime? batchExpiry;  // NEW: FEFO

  SaleItem({
    this.id,
    required this.productId,
    this.productName,
    required this.quantity,
    this.price = 0,
    this.buyingPrice = 0,
    this.vat = 0,
    this.controlled = false,
    this.customerName,
    this.customerCode,
    this.prescriptionFile,
    this.batchId,
    this.batchNumber,
    this.batchExpiry,
  });

  factory SaleItem.fromJson(Map<String, dynamic> json) {
    return SaleItem(
      id: json['id'],
      productId: json['product_id'],
      productName: json['product_name'],
      quantity: json['quantity'],
      price: (json['price'] as num?)?.toDouble() ?? 0,
      buyingPrice: (json['buying_price'] as num?)?.toDouble() ?? 0,
      vat: (json['vat'] as num?)?.toDouble() ?? 0,
      controlled: json['controlled'] ?? false,
      customerName: json['customer_name'],
      customerCode: json['customer_code'],
      prescriptionFile: json['prescription_file'],
      batchId: json['batch_id'],
      batchNumber: json['batch_number'],
      batchExpiry: json['batch_expiry'] != null
          ? DateTime.tryParse(json['batch_expiry'])
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'product_id': productId,
        'quantity': quantity,
        'customer_name': customerName,
        'customer_code': customerCode,
        'prescription_file': prescriptionFile,
      };
}

class Sale {
  final int id;
  final String invoiceNo;
  final double total;
  final double vat;
  final double discount;
  final String paymentMethod;
  final String? customerName;
  final String? customerPhone;
  final DateTime date;
  final List<SaleItem> items;

  Sale({
    required this.id,
    required this.invoiceNo,
    required this.total,
    required this.vat,
    required this.discount,
    required this.paymentMethod,
    this.customerName,
    this.customerPhone,
    required this.date,
    this.items = const [],
  });

  factory Sale.fromJson(Map<String, dynamic> json) {
    final items = (json['items'] as List? ?? [])
        .map((e) => SaleItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return Sale(
      id: json['id'],
      invoiceNo: json['invoice_no'],
      total: (json['total'] as num?)?.toDouble() ?? 0,
      vat: (json['vat'] as num?)?.toDouble() ?? 0,
      discount: (json['discount'] as num?)?.toDouble() ?? 0,
      paymentMethod: json['payment_method'] ?? '',
      customerName: json['customer_name'],
      customerPhone: json['customer_phone'],
      date: DateTime.parse(json['date']),
      items: items,
    );
  }
}