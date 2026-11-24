class User {
  final int id;
  final String username;
  final String? fullName;
  final String? phone;
  final String role;
  final bool isActive;

  User({
    required this.id,
    required this.username,
    this.fullName,
    this.phone,
    required this.role,
    required this.isActive,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'],
      username: json['username'],
      fullName: json['full_name'],
      phone: json['phone'],
      role: json['role'] ?? '',
      isActive: json['is_active'] ?? true,
    );
  }
}