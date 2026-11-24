class CartItem {
  final int id;
  final int productId;
  final int quantity;

  CartItem({
    required this.id,
    required this.productId,
    required this.quantity,
  });

  factory CartItem.fromJson(Map<String, dynamic> json) {
    return CartItem(
      id: json['id'],
      productId: json['product_id'],
      quantity: json['quantity'],
    );
  }
}

class CartItemCreate {
  final int productId;
  final int quantity;

  CartItemCreate({
    required this.productId,
    required this.quantity,
  });

  Map<String, dynamic> toJson() => {
        'product_id': productId,
        'quantity': quantity,
      };
}

class Cart {
  final int id;
  final int createdBy;
  final String status;
  final DateTime createdAt;
  final List<CartItem> items;

  Cart({
    required this.id,
    required this.createdBy,
    required this.status,
    required this.createdAt,
    required this.items,
  });

  factory Cart.fromJson(Map<String, dynamic> json) {
    final items = (json['items'] as List? ?? [])
        .map((e) => CartItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return Cart(
      id: json['id'],
      createdBy: json['created_by'],
      status: json['status'],
      createdAt: DateTime.parse(json['created_at']),
      items: items,
    );
  }
}