class Customer {
  final int id;
  final String name;
  final String? phone;
  final int? age;
  final String? gender;
  final String? address;
  final DateTime createdAt;

  Customer({
    required this.id,
    required this.name,
    this.phone,
    this.age,
    this.gender,
    this.address,
    required this.createdAt,
  });

  factory Customer.fromJson(Map<String, dynamic> json) {
    return Customer(
      id: json['id'],
      name: json['name'],
      phone: json['phone'],
      age: json['age'],
      gender: json['gender'],
      address: json['address'],
      createdAt: DateTime.parse(json['created_at']),
    );
  }
}

class CustomerVisit {
  final int id;
  final int? customerId;
  final int? userId;
  final DateTime visitDate;
  final String? notes;

  CustomerVisit({
    required this.id,
    this.customerId,
    this.userId,
    required this.visitDate,
    this.notes,
  });

  factory CustomerVisit.fromJson(Map<String, dynamic> json) {
    return CustomerVisit(
      id: json['id'],
      customerId: json['customer_id'],
      userId: json['user_id'],
      visitDate: DateTime.parse(json['visit_date']),
      notes: json['notes'],
    );
  }
}