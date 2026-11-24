class Prescription {
  final int id;
  final int saleItemId;
  final String filePath;
  final int uploadedBy;
  final DateTime uploadedAt;

  Prescription({
    required this.id,
    required this.saleItemId,
    required this.filePath,
    required this.uploadedBy,
    required this.uploadedAt,
  });

  factory Prescription.fromJson(Map<String, dynamic> json) {
    return Prescription(
      id: json['id'],
      saleItemId: json['sale_item_id'],
      filePath: json['file_path'],
      uploadedBy: json['uploaded_by'],
      uploadedAt: DateTime.parse(json['uploaded_at']),
    );
  }
}