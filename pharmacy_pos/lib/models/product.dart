class Product {
  final int id;
  final String name;
  final String productCode;
  final String? barcode;
  final String category;
  final double buyingPrice;
  final double price;
  final int quantity;
  final int reorderLevel;
  final bool vatApplicable;
  final bool controlled;
  final int maxAllowed;
  final String? supplier;
  final String? supplierInvoice;
  final bool isActive;
  final DateTime lastUpdated;
  final int? moleculeId;

  Product({
    required this.id,
    required this.name,
    required this.productCode,
    this.barcode,
    required this.category,
    required this.buyingPrice,
    required this.price,
    required this.quantity,
    required this.reorderLevel,
    required this.vatApplicable,
    required this.controlled,
    this.maxAllowed = 0,
    this.supplier,
    this.supplierInvoice,
    this.isActive = true,
    required this.lastUpdated,
    this.moleculeId,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'],
      name: json['name'],
      productCode: json['product_code'],
      barcode: json['barcode'],
      category: json['category'],
      buyingPrice: (json['buying_price'] as num?)?.toDouble() ?? 0,
      price: (json['price'] as num?)?.toDouble() ?? 0,
      quantity: json['quantity'] ?? 0,
      reorderLevel: json['reorder_level'] ?? 5,
      vatApplicable: json['vat_applicable'] ?? true,
      controlled: json['controlled'] ?? false,
      maxAllowed: json['max_allowed'] ?? 0,
      supplier: json['supplier'],
      supplierInvoice: json['supplier_invoice'],
      isActive: json['is_active'] ?? true,
      lastUpdated: DateTime.parse(json['last_updated']),
      moleculeId: json['molecule_id'],
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'product_code': productCode,
        'barcode': barcode,
        'category': category,
        'buying_price': buyingPrice,
        'price': price,
        'quantity': quantity,
        'reorder_level': reorderLevel,
        'vat_applicable': vatApplicable,
        'controlled': controlled,
        'max_allowed': maxAllowed,
        'supplier': supplier,
        'supplier_invoice': supplierInvoice,
        'is_active': isActive,
        'last_updated': lastUpdated.toIso8601String(),
        'molecule_id': moleculeId,
      };
}